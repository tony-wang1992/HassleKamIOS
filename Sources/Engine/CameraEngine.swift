import Foundation
import AVFoundation
import CoreImage
import Photos
import UIKit
import Combine

/// Core AVFoundation camera controller managing session lifecycle, multi-lens switching,
/// manual exposure/ISO/shutter/WB/focus, real-time filtered preview, double exposure, and RAW capture.
final class CameraEngine: NSObject, ObservableObject {
    // MARK: - Published UI State
    @Published var bodyMode: CameraBodyMode = .x2d
    @Published var captureMode: CaptureMode = .standard
    @Published var selectedPreset: FilmPreset = .naturalHNCS
    @Published var presetIntensity: Double = 1.0
    @Published var watermarkStyle: WatermarkStyle = .hasselbladClassic
    @Published var customPresets: [FilmPreset] = []

    @Published var availableLenses: [LensOption] = []
    @Published var activeLens: LensOption?

    // Manual parameters
    @Published var evBias: Float = 0.0
    @Published var isoValue: Float = 100.0
    @Published var shutterSeconds: Double = 1.0 / 120.0
    @Published var kelvinWB: Float = 5500.0
    @Published var focusPosition: Float = 0.5

    @Published var isAutoExposure: Bool = true
    @Published var isAutoWB: Bool = true
    @Published var isAutoFocus: Bool = true

    @Published var minISO: Float = 50.0
    @Published var maxISO: Float = 1600.0
    @Published var minShutter: Double = 1.0 / 4000.0
    @Published var maxShutter: Double = 1.0 / 2.0

    // Live readout
    @Published var currentISO: Int = 100
    @Published var currentShutter: Double = 1.0 / 120.0
    @Published var currentAperture: Double = 1.8

    // Double exposure state
    @Published var firstExposureImage: CIImage?
    @Published var isAwaitingSecondExposure: Bool = false

    // Capture feedback
    @Published var lastCapturedImage: UIImage?
    @Published var lastCapturedMeta: CapturedPhotoMeta?
    @Published var statusBanner: String?
    @Published var isCapturing: Bool = false
    @Published var permissionDenied: Bool = false

    // Live Metal preview bridge
    let pipeline = ImageProcessingPipeline()
    var onPreviewFrame: ((CIImage) -> Void)?

    // MARK: - Private AVFoundation properties
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.hasslekam.sessionQueue", qos: .userInitiated)
    private let videoQueue = DispatchQueue(label: "com.hasslekam.videoQueue", qos: .userInteractive)
    private var currentDevice: AVCaptureDevice?
    private var currentInput: AVCaptureDeviceInput?
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()

    private var rawTempData: Data?
    private var processedTempData: Data?
    private var pendingMeta: CapturedPhotoMeta?

    private let shutterHaptic = UIImpactFeedbackGenerator(style: .medium)
    private let tickHaptic = UISelectionFeedbackGenerator()

    var allPresets: [FilmPreset] {
        FilmPreset.builtInPresets + customPresets
    }

    override init() {
        super.init()
        shutterHaptic.prepare()
        tickHaptic.prepare()
    }

    // MARK: - Lifecycle

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStartSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.configureAndStartSession()
                    } else {
                        self?.permissionDenied = true
                    }
                }
            }
        default:
            DispatchQueue.main.async { self.permissionDenied = true }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    private func configureAndStartSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.inputs.isEmpty {
                self.discoverLenses()
                self.setupSession()
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    private func discoverLenses() {
        var lenses: [LensOption] = []

        if AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back) != nil {
            lenses.append(LensOption(id: "0.5x", label: "13mm", focalLengthMM: 13, deviceType: .builtInUltraWideCamera, zoomFactor: 1.0))
        }
        if AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil {
            lenses.append(LensOption(id: "1x", label: "24mm", focalLengthMM: 24, deviceType: .builtInWideAngleCamera, zoomFactor: 1.0))
            lenses.append(LensOption(id: "2x", label: "48mm", focalLengthMM: 48, deviceType: .builtInWideAngleCamera, zoomFactor: 2.0))
        }
        if AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back) != nil {
            lenses.append(LensOption(id: "3x", label: "77mm", focalLengthMM: 77, deviceType: .builtInTelephotoCamera, zoomFactor: 1.0))
        }

        let defaultLens = lenses.first(where: { $0.id == "1x" }) ?? lenses.first
        DispatchQueue.main.async {
            self.availableLenses = lenses
            self.activeLens = defaultLens
        }
    }

    private func setupSession() {
        session.beginConfiguration()
        session.sessionPreset = .photo

        let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(for: .video)

        guard let captureDevice = device,
              let input = try? AVCaptureDeviceInput(device: captureDevice),
              session.canAddInput(input) else {
            session.commitConfiguration()
            return
        }

        session.addInput(input)
        self.currentDevice = captureDevice
        self.currentInput = input

        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            photoOutput.isHighResolutionCaptureEnabled = true
            photoOutput.maxPhotoQualityPrioritization = .quality
            if photoOutput.isAppleProRAWSupported {
                photoOutput.isAppleProRAWEnabled = true
            }
        }

        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)

        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
            if let connection = videoOutput.connection(with: .video), connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }
        }

        session.commitConfiguration()
        syncDeviceCapabilities(captureDevice)
    }

    private func syncDeviceCapabilities(_ device: AVCaptureDevice) {
        let format = device.activeFormat
        let minI = format.minISO
        let maxI = min(format.maxISO, 6400)
        let minS = max(CMTimeGetSeconds(format.minExposureDuration), 1.0 / 8000.0)
        let maxS = min(CMTimeGetSeconds(format.maxExposureDuration), 1.0)
        let aperture = Double(device.lensAperture)

        DispatchQueue.main.async {
            self.minISO = minI
            self.maxISO = maxI
            self.minShutter = minS
            self.maxShutter = maxS
            self.currentAperture = aperture
            self.isoValue = max(minI, min(device.iso, maxI))
            self.shutterSeconds = max(minS, min(CMTimeGetSeconds(device.exposureDuration), maxS))
        }
    }

    // MARK: - Lens Switching

    func selectLens(_ lens: LensOption) {
        tickHaptic.selectionChanged()
        DispatchQueue.main.async { self.activeLens = lens }

        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard let newDevice = AVCaptureDevice.default(lens.deviceType, for: .video, position: .back) else {
                return
            }

            if self.currentDevice?.uniqueID != newDevice.uniqueID {
                self.session.beginConfiguration()
                if let oldInput = self.currentInput {
                    self.session.removeInput(oldInput)
                }
                if let newInput = try? AVCaptureDeviceInput(device: newDevice),
                   self.session.canAddInput(newInput) {
                    self.session.addInput(newInput)
                    self.currentInput = newInput
                    self.currentDevice = newDevice
                }
                if let connection = self.videoOutput.connection(with: .video), connection.isVideoOrientationSupported {
                    connection.videoOrientation = .portrait
                }
                self.session.commitConfiguration()
                self.syncDeviceCapabilities(newDevice)
            }

            do {
                try newDevice.lockForConfiguration()
                let clampedZoom = min(max(lens.zoomFactor, newDevice.minAvailableVideoZoomFactor), newDevice.maxAvailableVideoZoomFactor)
                newDevice.videoZoomFactor = clampedZoom
                newDevice.unlockForConfiguration()
            } catch {}
        }
    }

    // MARK: - Manual Controls

    func setExposureBias(_ bias: Float) {
        evBias = bias
        sessionQueue.async { [weak self] in
            guard let device = self?.currentDevice else { return }
            let clamped = min(max(bias, device.minExposureTargetBias), device.maxExposureTargetBias)
            do {
                try device.lockForConfiguration()
                if device.exposureMode != .continuousAutoExposure {
                    device.exposureMode = .continuousAutoExposure
                }
                device.setExposureTargetBias(clamped, completionHandler: nil)
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func setManualISOAndShutter(iso: Float, shutter: Double) {
        isAutoExposure = false
        isoValue = iso
        shutterSeconds = shutter

        sessionQueue.async { [weak self] in
            guard let device = self?.currentDevice else { return }
            let clampedISO = min(max(iso, device.activeFormat.minISO), device.activeFormat.maxISO)
            let minDur = CMTimeGetSeconds(device.activeFormat.minExposureDuration)
            let maxDur = CMTimeGetSeconds(device.activeFormat.maxExposureDuration)
            let clampedDur = min(max(shutter, minDur), maxDur)
            let cmDuration = CMTimeMakeWithSeconds(clampedDur, preferredTimescale: 1_000_000)

            do {
                try device.lockForConfiguration()
                device.setExposureModeCustom(duration: cmDuration, iso: clampedISO, completionHandler: nil)
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func resetAutoExposure() {
        isAutoExposure = true
        evBias = 0.0
        sessionQueue.async { [weak self] in
            guard let device = self?.currentDevice else { return }
            do {
                try device.lockForConfiguration()
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.setExposureTargetBias(0.0, completionHandler: nil)
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func setManualWhiteBalance(kelvin: Float) {
        isAutoWB = false
        kelvinWB = kelvin

        sessionQueue.async { [weak self] in
            guard let device = self?.currentDevice else { return }
            let tempAndTint = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(
                temperature: kelvin,
                tint: 0.0
            )
            var gains = device.deviceWhiteBalanceGains(for: tempAndTint)
            let maxGain = device.maxWhiteBalanceGain
            gains.redGain = min(max(gains.redGain, 1.0), maxGain)
            gains.greenGain = min(max(gains.greenGain, 1.0), maxGain)
            gains.blueGain = min(max(gains.blueGain, 1.0), maxGain)

            do {
                try device.lockForConfiguration()
                device.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func resetAutoWB() {
        isAutoWB = true
        sessionQueue.async { [weak self] in
            guard let device = self?.currentDevice else { return }
            do {
                try device.lockForConfiguration()
                if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                    device.whiteBalanceMode = .continuousAutoWhiteBalance
                }
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func setManualFocus(_ position: Float) {
        isAutoFocus = false
        focusPosition = position
        sessionQueue.async { [weak self] in
            guard let device = self?.currentDevice else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusModeSupported(.locked) {
                    device.setFocusModeLocked(lensPosition: min(max(position, 0.0), 1.0), completionHandler: nil)
                }
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func resetAutoFocus() {
        isAutoFocus = true
        sessionQueue.async { [weak self] in
            guard let device = self?.currentDevice else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func focusAt(normalizedPoint: CGPoint) {
        isAutoFocus = true
        sessionQueue.async { [weak self] in
            guard let device = self?.currentDevice else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = normalizedPoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported, self?.isAutoExposure == true {
                    device.exposurePointOfInterest = normalizedPoint
                    device.exposureMode = .autoExpose
                }
                device.unlockForConfiguration()
            } catch {}
        }
    }

    // MARK: - 3D LUT Import

    func importCubeLUT(url: URL) {
        do {
            let parsed = try pipeline.preloadLUT(url: url)
            let preset = FilmPreset.customLUT(name: parsed.name, url: url)
            DispatchQueue.main.async {
                if !self.customPresets.contains(preset) {
                    self.customPresets.append(preset)
                }
                self.selectedPreset = preset
                self.showBanner("已加载 3D LUT：\(parsed.name) (\(parsed.dimension)³)")
            }
        } catch {
            DispatchQueue.main.async {
                self.showBanner("LUT 加载失败：\(error.localizedDescription)")
            }
        }
    }

    func cancelDoubleExposure() {
        DispatchQueue.main.async {
            self.firstExposureImage = nil
            self.isAwaitingSecondExposure = false
            self.showBanner("已取消双重曝光")
        }
    }

    // MARK: - Photo Capture

    func capturePhoto() {
        guard !isCapturing else { return }
        shutterHaptic.impactOccurred()
        DispatchQueue.main.async { self.isCapturing = true }

        let focal = activeLens?.focalLengthMM ?? 24
        let meta = CapturedPhotoMeta(
            bodyMode: bodyMode,
            focalLengthMM: focal,
            aperture: currentAperture,
            shutterSeconds: currentShutter,
            iso: currentISO,
            presetName: selectedPreset.title,
            timestamp: Date()
        )
        self.pendingMeta = meta
        self.rawTempData = nil
        self.processedTempData = nil

        sessionQueue.async { [weak self] in
            guard let self else { return }

            let settings: AVCapturePhotoSettings
            if self.captureMode == .rawCapture,
               let rawFormat = self.photoOutput.availableRawPhotoPixelFormatTypes.first {
                settings = AVCapturePhotoSettings(
                    rawPixelFormatType: rawFormat,
                    processedFormat: [AVVideoCodecKey: AVVideoCodecType.jpeg]
                )
            } else {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            }

            settings.isHighResolutionPhotoEnabled = true
            settings.photoQualityPrioritization = .quality

            if let connection = self.photoOutput.connection(with: .video), connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }

            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func showBanner(_ text: String) {
        statusBanner = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            if self?.statusBanner == text {
                self?.statusBanner = nil
            }
        }
    }

    private func saveToPhotoLibrary(image: UIImage, rawData: Data?) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async {
                    self?.showBanner("未授予相册写入权限")
                }
                return
            }

            guard let jpegData = image.jpegData(compressionQuality: 0.96) else { return }

            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: jpegData, options: nil)
                if let rawData = rawData {
                    let rawOptions = PHAssetResourceCreationOptions()
                    rawOptions.shouldMoveFile = false
                    request.addResource(with: .alternatePhoto, data: rawData, options: rawOptions)
                }
            }) { [weak self] success, error in
                DispatchQueue.main.async {
                    if success {
                        self?.showBanner(rawData != nil ? "已保存 RAW + 成品图" : "已保存至相册")
                    } else {
                        self?.showBanner("保存失败：\(error?.localizedDescription ?? "未知错误")")
                    }
                }
            }
        }
    }
}

// MARK: - Live Video Frame Delegate
extension CameraEngine: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        if let device = currentDevice {
            let isoNow = Int(round(device.iso))
            let shutterNow = CMTimeGetSeconds(device.exposureDuration)
            if abs(isoNow - currentISO) > 5 || abs(shutterNow - currentShutter) > 0.002 {
                DispatchQueue.main.async {
                    self.currentISO = isoNow
                    self.currentShutter = shutterNow
                }
            }
        }

        let rawCI = CIImage(cvPixelBuffer: pixelBuffer)
        let cropped = pipeline.crop(rawCI, for: bodyMode)
        var processed = pipeline.applyPreset(selectedPreset, intensity: presetIntensity, to: cropped)

        // Ghost overlay when awaiting second frame of double exposure
        if isAwaitingSecondExposure, let first = firstExposureImage {
            processed = pipeline.blendDoubleExposure(base: first, overlay: processed)
        }

        onPreviewFrame?(processed)
    }
}

// MARK: - Photo Capture Delegate
extension CameraEngine: AVCapturePhotoCaptureDelegate {
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        if let error = error {
            DispatchQueue.main.async {
                self.isCapturing = false
                self.showBanner("拍摄失败：\(error.localizedDescription)")
            }
            return
        }

        guard let data = photo.fileDataRepresentation() else { return }
        if photo.isRawPhoto {
            self.rawTempData = data
        } else {
            self.processedTempData = data
        }
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        defer {
            DispatchQueue.main.async { self.isCapturing = false }
        }

        guard error == nil,
              let jpegData = processedTempData,
              let ciRaw = CIImage(data: jpegData, options: [.applyOrientationProperty: true]),
              let meta = pendingMeta else {
            return
        }

        let cropped = pipeline.crop(ciRaw, for: meta.bodyMode)
        let styled = pipeline.applyPreset(selectedPreset, intensity: presetIntensity, to: cropped)

        // Handle Double Exposure 2-step workflow
        if captureMode == .doubleExposure {
            if firstExposureImage == nil {
                DispatchQueue.main.async {
                    self.firstExposureImage = styled
                    self.isAwaitingSecondExposure = true
                    self.showBanner("第 1 张已锁定，请拍摄第 2 张合成")
                }
                return
            } else if let first = firstExposureImage {
                let blended = pipeline.blendDoubleExposure(base: first, overlay: styled)
                DispatchQueue.main.async {
                    self.firstExposureImage = nil
                    self.isAwaitingSecondExposure = false
                }
                finalizeAndSave(ciImage: blended, meta: meta, rawData: nil)
                return
            }
        }

        finalizeAndSave(ciImage: styled, meta: meta, rawData: rawTempData)
    }

    private func finalizeAndSave(ciImage: CIImage, meta: CapturedPhotoMeta, rawData: Data?) {
        guard let baseImage = pipeline.renderUIImage(from: ciImage) else { return }
        let finalImage = pipeline.applyWatermark(to: baseImage, style: watermarkStyle, meta: meta)

        DispatchQueue.main.async {
            self.lastCapturedImage = finalImage
            self.lastCapturedMeta = meta
        }
        saveToPhotoLibrary(image: finalImage, rawData: rawData)
    }
}
