import Foundation
import AVFoundation
import CoreImage
import Photos
import UIKit
import Combine

/// Represents a physical or virtual focal-length lens option on the current iPhone.
struct LensOption: Identifiable, Equatable {
    let id: String
    let label: String
    let focalLengthMM: Int
    let deviceType: AVCaptureDevice.DeviceType
    let zoomFactor: CGFloat
    let position: AVCaptureDevice.Position
}

/// Core AVFoundation controller supporting:
/// - Dual bodies: XPAN (65:24) & X2D II (4:3 / 16:9, moss green / obsidian)
/// - All 9 Shooting Modes: Normal, HQ, HQ RAW, UP, Fast, Night ART, Live Art (3s clip), Double Exposure, XPAN Panorama
/// - LUNA.4I AI HDR, LUNA.FR composition assistant, Aperture Starburst (f/1.48–f/4.0, 6–12 rays)
/// - 19 built-in film presets + persistent multi-import `.cube` 3D LUTs
/// - Pro manual EV / ISO / Shutter / WB / MF + tap-to-focus + pinch-to-zoom + flash + self-timer
/// - Mechanical sound effects, haptics, AI Volume Keys, XPAN negative flash, Widget deep links
final class CameraEngine: NSObject, ObservableObject {
    // MARK: - Published State

    @Published var bodyMode: CameraBodyMode = .xpan {
        didSet {
            UserDefaults.standard.set(bodyMode.rawValue, forKey: "hk_bodyMode")
            SharedStore.shared.updatePreset(preset: selectedPreset, bodyMode: bodyMode)
        }
    }
    @Published var x2dAspect: X2DAspectRatio = .ratio4x3 {
        didSet { UserDefaults.standard.set(x2dAspect.rawValue, forKey: "hk_x2dAspect") }
    }
    @Published var x2dTheme: X2DBodyTheme = .mossGreen {
        didSet { UserDefaults.standard.set(x2dTheme.rawValue, forKey: "hk_x2dTheme") }
    }
    @Published var orientationMode: ShootingOrientationMode = .auto {
        didSet {
            UserDefaults.standard.set(orientationMode.rawValue, forKey: "hk_orientationMode")
            OrientationManager.shared.apply(mode: orientationMode)
        }
    }
    @Published var interfaceOrientation: UIInterfaceOrientation = .portrait
    var isLandscape: Bool { interfaceOrientation.isLandscape }
    @Published var shootingMode: ShootingMode = .normal
    @Published var selectedPreset: FilmPreset = .hassleCinema {
        didSet {
            SharedStore.shared.updatePreset(preset: selectedPreset, bodyMode: bodyMode)
        }
    }
    @Published var presetIntensity: Double = 1.0
    @Published var watermarkStyle: WatermarkStyle = .hasselbladClassic {
        didSet { UserDefaults.standard.set(watermarkStyle.rawValue, forKey: "hk_watermark") }
    }
    @Published var customPresets: [FilmPreset] = []

    // 8.0 Noel features
    @Published var aiHDREnabled: Bool = true {
        didSet { UserDefaults.standard.set(aiHDREnabled, forKey: "hk_aiHDR") }
    }
    @Published var apertureStop: ApertureStop = .off
    @Published var gridStyle: GridStyle = .ruleOfThirds {
        didSet { UserDefaults.standard.set(gridStyle.rawValue, forKey: "hk_grid") }
    }
    @Published var showLevel: Bool = true {
        didSet { UserDefaults.standard.set(showLevel, forKey: "hk_level") }
    }
    @Published var selfTimer: SelfTimerOption = .off
    @Published var flashMode: AVCaptureDevice.FlashMode = .off
    @Published var doubleExposureBlend: DoubleExposureBlend = .screen {
        didSet { UserDefaults.standard.set(doubleExposureBlend.rawValue, forKey: "hk_deBlend") }
    }
    @Published var nightArtLightTrails: Bool = true
    @Published var soundEnabled: Bool = true {
        didSet {
            SoundAndHapticsManager.shared.soundEnabled = soundEnabled
            UserDefaults.standard.set(soundEnabled, forKey: "hk_sound")
        }
    }
    @Published var hapticsEnabled: Bool = true {
        didSet {
            SoundAndHapticsManager.shared.hapticsEnabled = hapticsEnabled
            UserDefaults.standard.set(hapticsEnabled, forKey: "hk_haptics")
        }
    }
    @Published var aiKeysEnabled: Bool = true {
        didSet {
            volumeController.isEnabled = aiKeysEnabled
            UserDefaults.standard.set(aiKeysEnabled, forKey: "hk_aiKeys")
        }
    }
    @Published var hasCompletedInitialIconSetup: Bool = false {
        didSet { UserDefaults.standard.set(hasCompletedInitialIconSetup, forKey: "hk_hasCompletedInitialIconSetup") }
    }
    @Published var photoStorageLocation: PhotoStorageLocation = .inApp {
        didSet {
            UserDefaults.standard.set(photoStorageLocation.rawValue, forKey: "hk_photoStorageLocation")
            refreshLatestThumbnailForCurrentStorage()
        }
    }
    @Published var inAppPhotos: [StoredPhotoRecord] = []
    @Published var activeIcon: AppIconOption = .defaultIcon

    // Lenses
    @Published var availableLenses: [LensOption] = []
    @Published var activeLens: LensOption?
    @Published var isUsingFrontCamera: Bool = false
    @Published var isSwitchingLens: Bool = false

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

    // Live telemetry readout
    @Published var currentISO: Int = 100
    @Published var currentShutter: Double = 1.0 / 120.0
    @Published var currentAperture: Double = 1.8

    // Special mode live states
    @Published var firstExposureImage: CIImage?
    @Published var isAwaitingSecondExposure: Bool = false
    @Published var countdownRemaining: Int = 0
    @Published var isRecordingNightArt: Bool = false
    @Published var nightArtProgress: Double = 0.0
    @Published var isRecordingPano: Bool = false
    @Published var panoFrameCount: Int = 0
    @Published var isRecordingLiveClip: Bool = false
    @Published var showNegativeFlash: Bool = false

    // Capture results & feedback
    @Published var lastCapturedImage: UIImage?
    @Published var lastCapturedBaseImage: UIImage?
    @Published var lastCapturedVideoURL: URL?
    @Published var lastCapturedMeta: CapturedPhotoMeta?
    @Published var statusBanner: String?
    @Published var isCapturing: Bool = false
    @Published var permissionDenied: Bool = false

    // Sub-engines
    let pipeline = ImageProcessingPipeline()
    let framingAssistant = FramingAssistantEngine()
    let volumeController = VolumeButtonController()
    let systemPhotoLibrary = SystemPhotoLibraryManager()
    var onPreviewFrame: ((CIImage) -> Void)?
    private let previewStateLock = NSLock()
    private var previewCallbackToken: UUID?
    private var latestPreviewFrame: CIImage?

    // MARK: - Private AVFoundation properties

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.hasslekam.sessionQueue", qos: .userInitiated)
    private let videoQueue = DispatchQueue(label: "com.hasslekam.videoQueue", qos: .userInteractive)
    private let workQueue = DispatchQueue(label: "com.hasslekam.workQueue", qos: .userInitiated)
    private var currentDevice: AVCaptureDevice?
    private var currentInput: AVCaptureDeviceInput?
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var currentVideoOrientation: AVCaptureVideoOrientation = .portrait
    private var isOrientationLockedForRecording: Bool = false

    // Photo capture buffers
    private var rawTempData: Data?
    private var processedTempData: Data?
    private var pendingMeta: CapturedPhotoMeta?
    private var hqFramesBuffer: [CIImage] = []
    private var isCollectingHQ: Bool = false

    // Night ART accumulation
    private var nightArtAccum: CIImage?
    private var nightArtFrameCount: Int = 0
    private let nightArtTargetFrames: Int = 22

    // XPAN Pano sweep frames
    private var panoFrames: [CIImage] = []
    private var lastPanoCaptureTime: CFAbsoluteTime = 0

    // Live Art 3-second clip writer
    private var assetWriter: AVAssetWriter?
    private var writerInput: AVAssetWriterInput?
    private var writerAdaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var liveClipURL: URL?
    private var liveClipStartTime: CMTime?
    private var liveClipTargetFinish: CFAbsoluteTime = 0
    private var liveWriterSize: CGSize = .zero
    private var pendingLiveBaseImage: UIImage?
    private var pendingLiveMeta: CapturedPhotoMeta?

    private var timerTask: DispatchWorkItem?
    private var pinchBaseZoom: CGFloat = 1.0

    var allPresets: [FilmPreset] {
        FilmPreset.builtInPresets + customPresets
    }

    override init() {
        super.init()
        loadPreferences()
        reloadInAppPhotos()
        refreshLatestThumbnailForCurrentStorage()
        customPresets = CubeLUTParser.loadPersistedPresets()
        syncActiveIconFromSystem()

        volumeController.isEnabled = aiKeysEnabled
        volumeController.onVolumeUp = { [weak self] in
            self?.cycleApertureStop()
        }
        volumeController.onVolumeDown = { [weak self] in
            self?.triggerShutter()
        }
    }

    private func loadPreferences() {
        let ud = UserDefaults.standard
        if let raw = ud.string(forKey: "hk_bodyMode"), let v = CameraBodyMode(rawValue: raw) { bodyMode = v }
        if let raw = ud.string(forKey: "hk_x2dAspect"), let v = X2DAspectRatio(rawValue: raw) { x2dAspect = v }
        if let raw = ud.string(forKey: "hk_x2dTheme"), let v = X2DBodyTheme(rawValue: raw) { x2dTheme = v }
        if let raw = ud.string(forKey: "hk_orientationMode"), let v = ShootingOrientationMode(rawValue: raw) {
            orientationMode = v
        }
        OrientationManager.shared.apply(mode: orientationMode)
        let initialOrientation = OrientationManager.shared.currentInterfaceOrientation()
        let resolvedOrientation: UIInterfaceOrientation = (initialOrientation == .unknown || initialOrientation == .portraitUpsideDown) ? .portrait : initialOrientation
        interfaceOrientation = resolvedOrientation
        currentVideoOrientation = Self.videoOrientation(for: resolvedOrientation)
        if let raw = ud.string(forKey: "hk_watermark"), let v = WatermarkStyle(rawValue: raw) { watermarkStyle = v }
        if let raw = ud.string(forKey: "hk_grid"), let v = GridStyle(rawValue: raw) { gridStyle = v }
        if let raw = ud.string(forKey: "hk_deBlend"), let v = DoubleExposureBlend(rawValue: raw) { doubleExposureBlend = v }
        if ud.object(forKey: "hk_aiHDR") != nil { aiHDREnabled = ud.bool(forKey: "hk_aiHDR") }
        if ud.object(forKey: "hk_level") != nil { showLevel = ud.bool(forKey: "hk_level") }
        if ud.object(forKey: "hk_sound") != nil { soundEnabled = ud.bool(forKey: "hk_sound") }
        if ud.object(forKey: "hk_haptics") != nil { hapticsEnabled = ud.bool(forKey: "hk_haptics") }
        if ud.object(forKey: "hk_aiKeys") != nil { aiKeysEnabled = ud.bool(forKey: "hk_aiKeys") }
        if ud.object(forKey: "hk_hasCompletedInitialIconSetup") != nil {
            hasCompletedInitialIconSetup = ud.bool(forKey: "hk_hasCompletedInitialIconSetup")
        }
        if let raw = ud.string(forKey: "hk_photoStorageLocation"),
           let loc = PhotoStorageLocation(rawValue: raw) {
            photoStorageLocation = loc
        }
        SoundAndHapticsManager.shared.soundEnabled = soundEnabled
        SoundAndHapticsManager.shared.hapticsEnabled = hapticsEnabled
    }

    private func syncActiveIconFromSystem() {
        let currentName = UIApplication.shared.alternateIconName
        if let match = AppIconOption.allCases.first(where: { $0.alternateIconName == currentName }) {
            activeIcon = match
        } else {
            activeIcon = .defaultIcon
        }
    }

    // MARK: - Lifecycle

    func start() {
        if aiKeysEnabled { volumeController.start() }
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
        volumeController.stop()
        cancelTimer()
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.isOrientationLockedForRecording = false
            guard self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    // MARK: - Orientation & Preview Callback Lifecycle

    static func videoOrientation(for orientation: UIInterfaceOrientation) -> AVCaptureVideoOrientation {
        switch orientation {
        case .landscapeLeft: return .landscapeLeft
        case .landscapeRight: return .landscapeRight
        case .portraitUpsideDown: return .portraitUpsideDown
        default: return .portrait
        }
    }

    func updateInterfaceOrientation(_ orientation: UIInterfaceOrientation) {
        guard orientation != .unknown, orientation != .portraitUpsideDown else { return }
        if Thread.isMainThread {
            if interfaceOrientation != orientation {
                interfaceOrientation = orientation
            }
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.interfaceOrientation != orientation else { return }
                self.interfaceOrientation = orientation
            }
        }

        let videoOri = Self.videoOrientation(for: orientation)
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.currentVideoOrientation = videoOri
            if !self.isOrientationLockedForRecording {
                self.applyOrientationToCaptureConnectionsLocked()
            }
        }
    }

    func toggleLandscapeShooting() {
        SoundAndHapticsManager.shared.tick()
        if !isLandscape {
            orientationMode = .landscape
            showBanner("已切换至横屏拍摄（支持左右翻转）")
        } else if orientationMode == .landscape {
            orientationMode = .auto
            OrientationManager.shared.requestOrientation(.portrait)
            showBanner("已返回竖屏拍摄（支持自动横屏）")
        } else {
            orientationMode = .portrait
            showBanner("已锁定竖屏拍摄")
        }
    }

    private func applyOrientationToCaptureConnectionsLocked(mirrorFront: Bool? = nil) {
        let shouldMirror = mirrorFront ?? (currentDevice?.position == .front)
        if let conn = videoOutput.connection(with: .video) {
            if conn.isVideoOrientationSupported {
                conn.videoOrientation = currentVideoOrientation
            }
            if conn.isVideoMirroringSupported {
                conn.isVideoMirrored = shouldMirror
            }
        }
        if let conn = photoOutput.connection(with: .video) {
            if conn.isVideoOrientationSupported {
                conn.videoOrientation = currentVideoOrientation
            }
            if conn.isVideoMirroringSupported {
                conn.isVideoMirrored = shouldMirror
            }
        }
    }

    private func setRecordingOrientationLock(_ locked: Bool) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.isOrientationLockedForRecording = locked
            if !locked {
                self.applyOrientationToCaptureConnectionsLocked()
            }
        }
    }

    @discardableResult
    func registerPreviewHandler(token: UUID, handler: @escaping (CIImage) -> Void) -> CIImage? {
        previewStateLock.lock()
        previewCallbackToken = token
        onPreviewFrame = handler
        let cached = latestPreviewFrame
        previewStateLock.unlock()
        return cached
    }

    func unregisterPreviewHandler(token: UUID) {
        previewStateLock.lock()
        if previewCallbackToken == token {
            previewCallbackToken = nil
            onPreviewFrame = nil
        }
        previewStateLock.unlock()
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
            lenses.append(LensOption(id: "0.5x", label: "13mm", focalLengthMM: 13, deviceType: .builtInUltraWideCamera, zoomFactor: 1.0, position: .back))
        }
        if AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil {
            lenses.append(LensOption(id: "1x", label: "24mm", focalLengthMM: 24, deviceType: .builtInWideAngleCamera, zoomFactor: 1.0, position: .back))
            lenses.append(LensOption(id: "2x", label: "48mm", focalLengthMM: 48, deviceType: .builtInWideAngleCamera, zoomFactor: 2.0, position: .back))
        }
        if AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back) != nil {
            lenses.append(LensOption(id: "3x", label: "77mm", focalLengthMM: 77, deviceType: .builtInTelephotoCamera, zoomFactor: 1.0, position: .back))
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
            applyOrientationToCaptureConnectionsLocked(mirrorFront: captureDevice.position == .front)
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

    // MARK: - Deep Link from Widgets

    func handleDeepLink(_ url: URL) {
        guard url.scheme == "hasslekam" else { return }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).compactMap { item -> (String, String)? in
            guard let v = item.value else { return nil }
            return (item.name, v)
        })

        if let bodyRaw = items["body"] {
            if bodyRaw == "xpan" { bodyMode = .xpan }
            else if bodyRaw == "x2d" { bodyMode = .x2d }
        }
        if let modeRaw = items["mode"], let m = ShootingMode(rawValue: modeRaw) {
            shootingMode = m
        }
        if let presetKey = items["preset"], let p = FilmPreset.fromKey(presetKey) {
            selectedPreset = p
            showBanner("已切换色彩：\(p.title)")
        } else if let modeRaw = items["mode"], let m = ShootingMode(rawValue: modeRaw) {
            showBanner("已切换：\(bodyMode.rawValue) · \(m.displayTitle)")
        }
    }

    // MARK: - First-Launch Icon Setup

    func completeInitialIconSetup() {
        hasCompletedInitialIconSetup = true
    }

    // MARK: - App Icon Switching (11 Icons)

    func setAppIcon(_ option: AppIconOption) {
        guard UIApplication.shared.supportsAlternateIcons else {
            showBanner("当前设备不支持更换应用图标")
            return
        }
        UIApplication.shared.setAlternateIconName(option.alternateIconName) { [weak self] error in
            DispatchQueue.main.async {
                if let error = error {
                    self?.showBanner("图标切换失败：\(error.localizedDescription)")
                } else {
                    self?.activeIcon = option
                    SoundAndHapticsManager.shared.notifySuccess()
                    self?.showBanner("已切换图标：\(option.title)")
                }
            }
        }
    }

    // MARK: - Quick Toggles

    func cycleApertureStop() {
        SoundAndHapticsManager.shared.tick()
        apertureStop = apertureStop.next()
        showBanner("光圈星芒：\(apertureStop.label)" + (apertureStop.rays > 0 ? "（\(apertureStop.rays) 道）" : ""))
    }

    func cycleFlashMode() {
        SoundAndHapticsManager.shared.tick()
        switch flashMode {
        case .off: flashMode = .auto; showBanner("闪光灯：自动")
        case .auto: flashMode = .on; showBanner("闪光灯：开启")
        default: flashMode = .off; showBanner("闪光灯：关闭")
        }
    }

    func cycleTimer() {
        SoundAndHapticsManager.shared.tick()
        selfTimer = selfTimer.next()
        showBanner("倒计时快门：\(selfTimer.label)")
    }

    // MARK: - Lens Switching & Front Toggle

    func selectLens(_ lens: LensOption) {
        SoundAndHapticsManager.shared.tick()
        DispatchQueue.main.async {
            self.isSwitchingLens = true
            self.activeLens = lens
            self.isUsingFrontCamera = (lens.position == .front)
        }

        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard let newDevice = AVCaptureDevice.default(lens.deviceType, for: .video, position: lens.position) else {
                DispatchQueue.main.async { self.isSwitchingLens = false }
                return
            }

            if self.currentDevice?.uniqueID != newDevice.uniqueID {
                self.session.beginConfiguration()
                if let oldInput = self.currentInput { self.session.removeInput(oldInput) }
                if let newInput = try? AVCaptureDeviceInput(device: newDevice), self.session.canAddInput(newInput) {
                    self.session.addInput(newInput)
                    self.currentInput = newInput
                    self.currentDevice = newDevice
                }
                applyOrientationToCaptureConnectionsLocked(mirrorFront: lens.position == .front)
                self.session.commitConfiguration()
                self.syncDeviceCapabilities(newDevice)
            }

            do {
                try newDevice.lockForConfiguration()
                let clamped = min(max(lens.zoomFactor, newDevice.minAvailableVideoZoomFactor), newDevice.maxAvailableVideoZoomFactor)
                newDevice.videoZoomFactor = clamped
                newDevice.unlockForConfiguration()
            } catch {}

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                self.isSwitchingLens = false
            }
        }
    }

    func toggleFrontBackCamera() {
        if isUsingFrontCamera {
            if let wide = availableLenses.first(where: { $0.id == "1x" }) ?? availableLenses.first {
                selectLens(wide)
            }
        } else {
            let front = LensOption(id: "front", label: "前置", focalLengthMM: 23, deviceType: .builtInWideAngleCamera, zoomFactor: 1.0, position: .front)
            selectLens(front)
        }
    }

    func handlePinchZoom(scale: CGFloat, began: Bool) {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.currentDevice else { return }
            if began {
                self.pinchBaseZoom = device.videoZoomFactor
                return
            }
            let target = min(max(self.pinchBaseZoom * scale, device.minAvailableVideoZoomFactor), min(device.maxAvailableVideoZoomFactor, 8.0))
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = target
                device.unlockForConfiguration()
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
                if device.exposureMode != .continuousAutoExposure { device.exposureMode = .continuousAutoExposure }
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
            let clampedDur = min(max(shutter, CMTimeGetSeconds(device.activeFormat.minExposureDuration)), CMTimeGetSeconds(device.activeFormat.maxExposureDuration))
            do {
                try device.lockForConfiguration()
                device.setExposureModeCustom(duration: CMTimeMakeWithSeconds(clampedDur, preferredTimescale: 1_000_000), iso: clampedISO, completionHandler: nil)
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
                if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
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
            var gains = device.deviceWhiteBalanceGains(for: .init(temperature: kelvin, tint: 0.0))
            let maxG = device.maxWhiteBalanceGain
            gains.redGain = min(max(gains.redGain, 1.0), maxG)
            gains.greenGain = min(max(gains.greenGain, 1.0), maxG)
            gains.blueGain = min(max(gains.blueGain, 1.0), maxG)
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
                if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { device.whiteBalanceMode = .continuousAutoWhiteBalance }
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
                if device.isFocusModeSupported(.locked) { device.setFocusModeLocked(lensPosition: min(max(position, 0.0), 1.0), completionHandler: nil) }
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
                if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func focusAt(normalizedPoint: CGPoint) {
        isAutoFocus = true
        SoundAndHapticsManager.shared.playFocusLock()
        sessionQueue.async { [weak self] in
            guard let self, let device = self.currentDevice else { return }
            let isFront = (device.position == .front)
            let u = isFront ? (1.0 - normalizedPoint.x) : normalizedPoint.x
            let v = normalizedPoint.y
            let rawSensorPt: CGPoint
            switch self.currentVideoOrientation {
            case .portrait:
                rawSensorPt = CGPoint(x: v, y: 1.0 - u)
            case .landscapeRight:
                rawSensorPt = CGPoint(x: u, y: v)
            case .landscapeLeft:
                rawSensorPt = CGPoint(x: 1.0 - u, y: 1.0 - v)
            case .portraitUpsideDown:
                rawSensorPt = CGPoint(x: 1.0 - v, y: u)
            @unknown default:
                rawSensorPt = CGPoint(x: v, y: 1.0 - u)
            }
            let sensorPoint = CGPoint(
                x: min(max(rawSensorPt.x, 0.0), 1.0),
                y: min(max(rawSensorPt.y, 0.0), 1.0)
            )
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = sensorPoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported, self.isAutoExposure == true {
                    device.exposurePointOfInterest = sensorPoint
                    device.exposureMode = .autoExpose
                }
                device.unlockForConfiguration()
            } catch {}
        }
    }

    // MARK: - Persistent 3D LUT Management (up to 10 per import)

    func importCubeLUTs(urls: [URL]) {
        let limited = Array(urls.prefix(CubeLUTParser.maxBatchImport))
        var loadedCount = 0
        var lastPreset: FilmPreset?

        for url in limited {
            do {
                let (filename, parsed) = try CubeLUTParser.importAndPersist(from: url)
                let _ = try? pipeline.preloadLUT(filename: filename)
                let preset = FilmPreset.customLUT(name: parsed.name, filename: filename)
                loadedCount += 1
                lastPreset = preset
                DispatchQueue.main.async {
                    if !self.customPresets.contains(preset) {
                        self.customPresets.append(preset)
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.showBanner("LUT 导入失败：\(error.localizedDescription)")
                }
            }
        }

        if loadedCount > 0, let lp = lastPreset {
            DispatchQueue.main.async {
                self.selectedPreset = lp
                SoundAndHapticsManager.shared.notifySuccess()
                self.showBanner(loadedCount == 1 ? "已导入 3D LUT：\(lp.title)" : "成功导入 \(loadedCount) 个 3D LUT")
            }
        }
    }

    func deleteCustomLUT(_ preset: FilmPreset) {
        guard case .customLUT(_, let filename) = preset else { return }
        CubeLUTParser.deletePersisted(filename: filename)
        pipeline.evictLUT(filename: filename)
        customPresets.removeAll { $0 == preset }
        if selectedPreset == preset { selectedPreset = .hassleCinema }
        showBanner("已删除自定义 LUT")
    }

    func cancelDoubleExposure() {
        firstExposureImage = nil
        isAwaitingSecondExposure = false
        showBanner("已取消双重曝光")
    }

    // MARK: - Shutter Trigger & Timer

    func triggerShutter() {
        if isRecordingPano {
            finishXPANPanorama()
            return
        }
        if isRecordingNightArt {
            finishNightArtEarly()
            return
        }
        guard !isCapturing, countdownRemaining == 0 else { return }

        if selfTimer == .off {
            executeCaptureForCurrentMode()
        } else {
            startCountdown(seconds: selfTimer.rawValue)
        }
    }

    private func startCountdown(seconds: Int) {
        countdownRemaining = seconds
        SoundAndHapticsManager.shared.playTimerTick()
        scheduleNextCountdownTick()
    }

    private func scheduleNextCountdownTick() {
        let task = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.countdownRemaining > 1 {
                self.countdownRemaining -= 1
                SoundAndHapticsManager.shared.playTimerTick()
                self.scheduleNextCountdownTick()
            } else {
                self.countdownRemaining = 0
                self.executeCaptureForCurrentMode()
            }
        }
        timerTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: task)
    }

    private func cancelTimer() {
        timerTask?.cancel()
        timerTask = nil
        countdownRemaining = 0
    }

    private func executeCaptureForCurrentMode() {
        // Trigger XPAN film-negative flash effect + mechanical shutter sound
        SoundAndHapticsManager.shared.playShutter(for: bodyMode)
        if bodyMode == .xpan {
            DispatchQueue.main.async {
                self.showNegativeFlash = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                    self.showNegativeFlash = false
                }
            }
        }

        switch shootingMode {
        case .nightArt:
            beginNightArtCapture()
        case .xpanPano:
            beginXPANPanorama()
        case .hq:
            beginHQMultiFrameCapture()
        case .liveArt:
            beginLiveArtCapture()
        case .normal, .hqRaw, .up, .fast, .doubleExposure:
            captureStillPhoto(useRaw: shootingMode == .hqRaw, highSpeed: shootingMode == .fast)
        }
    }

    private func makeMeta(width: Int = 0, height: Int = 0) -> CapturedPhotoMeta {
        CapturedPhotoMeta(
            bodyMode: bodyMode,
            x2dAspect: x2dAspect,
            shootingMode: shootingMode,
            focalLengthMM: activeLens?.focalLengthMM ?? 24,
            aperture: currentAperture,
            simulatedApertureLabel: apertureStop.shortLabel,
            shutterSeconds: currentShutter,
            iso: currentISO,
            presetName: selectedPreset.title,
            presetKey: selectedPreset.internalKey,
            isAIHDR: aiHDREnabled,
            timestamp: Date(),
            width: width,
            height: height
        )
    }

    // MARK: - Still / HQ / RAW / Fast / UP / Double Exposure

    private func captureStillPhoto(useRaw: Bool, highSpeed: Bool) {
        isCapturing = true
        pendingMeta = makeMeta()
        rawTempData = nil
        processedTempData = nil

        sessionQueue.async { [weak self] in
            guard let self else { return }
            let settings: AVCapturePhotoSettings
            if useRaw, let rawFmt = self.photoOutput.availableRawPhotoPixelFormatTypes.first {
                settings = AVCapturePhotoSettings(
                    rawPixelFormatType: rawFmt,
                    processedFormat: [AVVideoCodecKey: AVVideoCodecType.jpeg]
                )
            } else {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            }
            settings.isHighResolutionPhotoEnabled = !highSpeed
            settings.photoQualityPrioritization = highSpeed ? .speed : .quality
            if self.photoOutput.supportedFlashModes.contains(self.flashMode) {
                settings.flashMode = self.flashMode
            }
            if let conn = self.photoOutput.connection(with: .video), conn.isVideoOrientationSupported {
                conn.videoOrientation = self.currentVideoOrientation
                if conn.isVideoMirroringSupported { conn.isVideoMirrored = self.isUsingFrontCamera }
            }
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func beginHQMultiFrameCapture() {
        isCapturing = true
        setRecordingOrientationLock(true)
        hqFramesBuffer.removeAll()
        isCollectingHQ = true
        showBanner("HQ 多帧降噪合成中...")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
            guard let self, self.isCollectingHQ else { return }
            self.isCollectingHQ = false
            let frames = self.hqFramesBuffer
            self.hqFramesBuffer.removeAll()
            guard !frames.isEmpty else {
                self.setRecordingOrientationLock(false)
                self.isCapturing = false
                self.showBanner("HQ 合成帧不足，请重试")
                return
            }
            self.workQueue.async {
                defer { self.setRecordingOrientationLock(false) }
                let meta = self.makeMeta()
                if let blended = self.pipeline.blendMultiFrameHQ(frames) {
                    let hdr = self.pipeline.applyLunaAIHDR(to: blended, enabled: self.aiHDREnabled, isPreview: false)
                    let star = self.pipeline.applyApertureStarburst(to: hdr, stop: self.apertureStop, isPreview: false)
                    let styled = self.pipeline.applyPreset(self.selectedPreset, intensity: self.presetIntensity, to: star)
                    self.finalizeAndSave(ciImage: styled, meta: meta, rawData: nil, videoURL: nil)
                }
                DispatchQueue.main.async { self.isCapturing = false }
            }
        }
    }

    // MARK: - Night ART Long-Exposure Accumulation

    private func beginNightArtCapture() {
        isCapturing = true
        setRecordingOrientationLock(true)
        nightArtAccum = nil
        nightArtFrameCount = 0
        nightArtProgress = 0.0
        isRecordingNightArt = true
        showBanner(nightArtLightTrails ? "夜景 ART 光轨曝光中，轻按可提前结束" : "夜景 ART 弱光合成中...")
    }

    private func finishNightArtEarly() {
        guard isRecordingNightArt else { return }
        isRecordingNightArt = false
        let result = nightArtAccum
        nightArtAccum = nil
        nightArtProgress = 0
        guard let finalCI = result else {
            setRecordingOrientationLock(false)
            isCapturing = false
            return
        }
        let meta = makeMeta()
        workQueue.async { [weak self] in
            guard let self else { return }
            defer { self.setRecordingOrientationLock(false) }
            let hdr = self.pipeline.applyLunaAIHDR(to: finalCI, enabled: self.aiHDREnabled, isPreview: false)
            let star = self.pipeline.applyApertureStarburst(to: hdr, stop: self.apertureStop, isPreview: false)
            let styled = self.pipeline.applyPreset(self.selectedPreset, intensity: self.presetIntensity, to: star)
            self.finalizeAndSave(ciImage: styled, meta: meta, rawData: nil, videoURL: nil)
            DispatchQueue.main.async { self.isCapturing = false }
        }
    }

    // MARK: - XPAN Panorama Guided Sweep

    private func beginXPANPanorama() {
        setRecordingOrientationLock(true)
        panoFrames.removeAll()
        panoFrameCount = 0
        lastPanoCaptureTime = 0
        isRecordingPano = true
        isCapturing = false // keep shutter button tappable to stop
        showBanner("请保持水平向右平稳移动，再按快门完成拼接")
    }

    func finishXPANPanorama() {
        guard isRecordingPano else { return }
        isRecordingPano = false
        let frames = panoFrames
        panoFrames.removeAll()
        panoFrameCount = 0
        guard !frames.isEmpty else {
            setRecordingOrientationLock(false)
            showBanner("未采集到全景帧")
            return
        }
        isCapturing = true
        showBanner("正在拼接 XPAN 超宽幅全景（\(frames.count) 帧）...")
        let meta = makeMeta()
        workQueue.async { [weak self] in
            guard let self else { return }
            defer { self.setRecordingOrientationLock(false) }
            if let stitched = self.pipeline.stitchXPANPanorama(frames: frames) {
                let updatedMeta = CapturedPhotoMeta(
                    bodyMode: .xpan,
                    x2dAspect: meta.x2dAspect,
                    shootingMode: .xpanPano,
                    focalLengthMM: meta.focalLengthMM,
                    aperture: meta.aperture,
                    simulatedApertureLabel: meta.simulatedApertureLabel,
                    shutterSeconds: meta.shutterSeconds,
                    iso: meta.iso,
                    presetName: meta.presetName,
                    presetKey: meta.presetKey,
                    isAIHDR: meta.isAIHDR,
                    timestamp: meta.timestamp,
                    width: Int(stitched.size.width),
                    height: Int(stitched.size.height)
                )
                let framed = self.pipeline.applyWatermark(to: stitched, style: self.watermarkStyle, meta: updatedMeta)
                DispatchQueue.main.async {
                    self.lastCapturedBaseImage = stitched
                    self.lastCapturedImage = framed
                    self.lastCapturedVideoURL = nil
                    self.lastCapturedMeta = updatedMeta
                    self.isCapturing = false
                }
                SharedStore.shared.saveLastCapture(image: stitched, meta: updatedMeta)
                self.persistCapturedMedia(
                    finalImage: framed,
                    baseImage: stitched,
                    meta: updatedMeta,
                    watermarkStyle: self.watermarkStyle,
                    rawData: nil,
                    videoURL: nil
                )
            } else {
                DispatchQueue.main.async {
                    self.isCapturing = false
                    self.showBanner("全景拼接失败，请重试")
                }
            }
        }
    }

    // MARK: - Live Art 3s Video + Framed Still

    private func beginLiveArtCapture() {
        isCapturing = true
        setRecordingOrientationLock(true)
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("hasslekam_live_\(Int(Date().timeIntervalSince1970)).mov")
        try? FileManager.default.removeItem(at: tempURL)
        liveClipURL = tempURL
        liveClipStartTime = nil
        liveClipTargetFinish = CFAbsoluteTimeGetCurrent() + 2.8
        liveWriterSize = .zero
        pendingLiveBaseImage = nil
        pendingLiveMeta = makeMeta()
        isRecordingLiveClip = true
        showBanner("Live Art 动态照片录制中（3s）...")
    }

    private func setupLiveWriter(width: Int, height: Int, url: URL) -> Bool {
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mov) else { return false }
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = true
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )
        guard writer.canAdd(input) else { return false }
        writer.add(input)
        writer.startWriting()
        self.assetWriter = writer
        self.writerInput = input
        self.writerAdaptor = adaptor
        self.liveWriterSize = CGSize(width: width, height: height)
        return true
    }

    private func appendLiveArtFrame(_ ciImage: CIImage, pts: CMTime) {
        let w = max(2, Int(ciImage.extent.width) & ~1)
        let h = max(2, Int(ciImage.extent.height) & ~1)

        if assetWriter == nil, let url = liveClipURL {
            guard setupLiveWriter(width: w, height: h, url: url) else {
                isRecordingLiveClip = false
                setRecordingOrientationLock(false)
                isCapturing = false
                return
            }
            liveClipStartTime = pts
            assetWriter?.startSession(atSourceTime: pts)
        }

        if Int(liveWriterSize.width) != w || Int(liveWriterSize.height) != h {
            return
        }

        guard let input = writerInput,
              let adaptor = writerAdaptor,
              let pool = adaptor.pixelBufferPool,
              input.isReadyForMoreMediaData else { return }

        var pb: CVPixelBuffer?
        let status = CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
        if status == kCVReturnSuccess, let buffer = pb {
            pipeline.ciContext.render(ciImage, to: buffer, bounds: CGRect(x: 0, y: 0, width: w, height: h), colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
            adaptor.append(buffer, withPresentationTime: pts)
        }

        // Capture middle keyframe for still image
        if pendingLiveBaseImage == nil, CFAbsoluteTimeGetCurrent() >= liveClipTargetFinish - 1.4 {
            pendingLiveBaseImage = pipeline.renderUIImage(from: ciImage)
        }

        if CFAbsoluteTimeGetCurrent() >= liveClipTargetFinish {
            finishLiveArtWriter()
        }
    }

    private func finishLiveArtWriter() {
        isRecordingLiveClip = false
        liveWriterSize = .zero
        guard let writer = assetWriter, let input = writerInput, let outURL = liveClipURL else {
            setRecordingOrientationLock(false)
            DispatchQueue.main.async { self.isCapturing = false }
            return
        }
        let capturedBase = pendingLiveBaseImage
        let meta = pendingLiveMeta ?? makeMeta()
        assetWriter = nil
        writerInput = nil
        writerAdaptor = nil

        input.markAsFinished()
        writer.finishWriting { [weak self] in
            guard let self else { return }
            self.setRecordingOrientationLock(false)
            if let base = capturedBase {
                let updatedMeta = CapturedPhotoMeta(
                    bodyMode: meta.bodyMode, x2dAspect: meta.x2dAspect, shootingMode: .liveArt,
                    focalLengthMM: meta.focalLengthMM, aperture: meta.aperture,
                    simulatedApertureLabel: meta.simulatedApertureLabel, shutterSeconds: meta.shutterSeconds,
                    iso: meta.iso, presetName: meta.presetName, presetKey: meta.presetKey,
                    isAIHDR: meta.isAIHDR, timestamp: meta.timestamp,
                    width: Int(base.size.width), height: Int(base.size.height)
                )
                let framed = self.pipeline.applyWatermark(to: base, style: self.watermarkStyle, meta: updatedMeta)
                DispatchQueue.main.async {
                    self.lastCapturedBaseImage = base
                    self.lastCapturedImage = framed
                    self.lastCapturedVideoURL = outURL
                    self.lastCapturedMeta = updatedMeta
                    self.isCapturing = false
                }
                SharedStore.shared.saveLastCapture(image: base, meta: updatedMeta)
                self.persistCapturedMedia(
                    finalImage: framed,
                    baseImage: base,
                    meta: updatedMeta,
                    watermarkStyle: self.watermarkStyle,
                    rawData: nil,
                    videoURL: outURL
                )
            } else {
                DispatchQueue.main.async { self.isCapturing = false }
            }
        }
    }

    // MARK: - Finalize & Save

    private func finalizeAndSave(ciImage: CIImage, meta: CapturedPhotoMeta, rawData: Data?, videoURL: URL?) {
        guard let baseImage = pipeline.renderUIImage(from: ciImage) else { return }
        let updatedMeta = CapturedPhotoMeta(
            bodyMode: meta.bodyMode, x2dAspect: meta.x2dAspect, shootingMode: meta.shootingMode,
            focalLengthMM: meta.focalLengthMM, aperture: meta.aperture,
            simulatedApertureLabel: meta.simulatedApertureLabel, shutterSeconds: meta.shutterSeconds,
            iso: meta.iso, presetName: meta.presetName, presetKey: meta.presetKey,
            isAIHDR: meta.isAIHDR, timestamp: meta.timestamp,
            width: Int(baseImage.size.width), height: Int(baseImage.size.height)
        )
        let finalImage = pipeline.applyWatermark(to: baseImage, style: watermarkStyle, meta: updatedMeta)

        DispatchQueue.main.async {
            self.lastCapturedBaseImage = baseImage
            self.lastCapturedImage = finalImage
            self.lastCapturedVideoURL = videoURL
            self.lastCapturedMeta = updatedMeta
        }
        SharedStore.shared.saveLastCapture(image: baseImage, meta: updatedMeta)
        persistCapturedMedia(
            finalImage: finalImage,
            baseImage: baseImage,
            meta: updatedMeta,
            watermarkStyle: watermarkStyle,
            rawData: rawData,
            videoURL: videoURL
        )
    }

    func reloadInAppPhotos() {
        let records = AppPhotoStore.shared.loadRecords()
        if Thread.isMainThread {
            inAppPhotos = records
        } else {
            DispatchQueue.main.async {
                self.inAppPhotos = records
            }
        }
    }

    func refreshLatestThumbnailForCurrentStorage() {
        if photoStorageLocation == .inApp {
            let latest = inAppPhotos.first
            let thumb = latest.flatMap { AppPhotoStore.shared.loadThumbnail(for: $0) }
            if Thread.isMainThread {
                lastCapturedImage = thumb
            } else {
                DispatchQueue.main.async {
                    self.lastCapturedImage = thumb
                }
            }
        } else {
            systemPhotoLibrary.fetchLatestThumbnail { [weak self] image in
                guard let self, self.photoStorageLocation == .systemAlbum else { return }
                if let image = image {
                    self.lastCapturedImage = image
                }
            }
        }
    }

    func deleteInAppPhotos(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        let updated = AppPhotoStore.shared.delete(ids: ids)
        DispatchQueue.main.async {
            self.inAppPhotos = updated
            if let first = updated.first {
                self.lastCapturedImage = AppPhotoStore.shared.loadThumbnail(for: first)
                self.lastCapturedBaseImage = AppPhotoStore.shared.loadBaseImage(for: first)
                self.lastCapturedMeta = first.meta
                self.lastCapturedVideoURL = AppPhotoStore.shared.videoURL(for: first)
            } else {
                self.lastCapturedImage = nil
                self.lastCapturedBaseImage = nil
                self.lastCapturedMeta = nil
                self.lastCapturedVideoURL = nil
            }
            SoundAndHapticsManager.shared.tick()
            self.showBanner("已删除 \(ids.count) 张照片")
        }
    }

    func exportInAppPhotoToSystemAlbum(_ record: StoredPhotoRecord) {
        workQueue.async { [weak self] in
            guard let self else { return }
            guard let fullImage = AppPhotoStore.shared.loadFullImage(for: record) else {
                DispatchQueue.main.async {
                    self.showBanner("读取 App 内照片失败")
                }
                return
            }
            let rawData = AppPhotoStore.shared.rawData(for: record)
            let videoURL = AppPhotoStore.shared.videoURL(for: record)
            self.saveToPhotoLibrary(image: fullImage, rawData: rawData, videoURL: videoURL)
        }
    }

    private func persistCapturedMedia(
        finalImage: UIImage,
        baseImage: UIImage,
        meta: CapturedPhotoMeta,
        watermarkStyle: WatermarkStyle,
        rawData: Data?,
        videoURL: URL?
    ) {
        if photoStorageLocation == .inApp {
            let saved = AppPhotoStore.shared.savePhoto(
                finalImage: finalImage,
                baseImage: baseImage,
                meta: meta,
                watermarkStyle: watermarkStyle,
                rawData: rawData,
                videoURL: videoURL
            )
            let updatedRecords = AppPhotoStore.shared.loadRecords()
            DispatchQueue.main.async {
                self.inAppPhotos = updatedRecords
                if let saved = saved {
                    if let persistentVideo = AppPhotoStore.shared.videoURL(for: saved) {
                        self.lastCapturedVideoURL = persistentVideo
                    }
                    SoundAndHapticsManager.shared.notifySuccess()
                    if rawData != nil { self.showBanner("已保存 RAW + 成品图至 App 内") }
                    else if videoURL != nil { self.showBanner("已保存 Live Art 至 App 内") }
                    else { self.showBanner("已保存至 App 内相册") }
                } else {
                    self.showBanner("保存至 App 内失败")
                }
            }
        } else {
            saveToPhotoLibrary(image: finalImage, rawData: rawData, videoURL: videoURL)
        }
    }

    func saveReFramedCopy(
        _ image: UIImage,
        baseImage: UIImage? = nil,
        meta: CapturedPhotoMeta? = nil,
        watermarkStyle: WatermarkStyle? = nil
    ) {
        if photoStorageLocation == .inApp {
            let resolvedMeta = meta ?? makeMeta(width: Int(image.size.width), height: Int(image.size.height))
            let resolvedBase = baseImage ?? image
            let resolvedStyle = watermarkStyle ?? self.watermarkStyle
            workQueue.async { [weak self] in
                guard let self else { return }
                self.persistCapturedMedia(
                    finalImage: image,
                    baseImage: resolvedBase,
                    meta: resolvedMeta,
                    watermarkStyle: resolvedStyle,
                    rawData: nil,
                    videoURL: nil
                )
            }
        } else {
            saveToPhotoLibrary(image: image, rawData: nil, videoURL: nil)
        }
    }

    private func saveToPhotoLibrary(image: UIImage, rawData: Data?, videoURL: URL?) {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { self?.showBanner("未授予相册权限，无法保存至本机相册") }
                return
            }
            guard let jpegData = image.jpegData(compressionQuality: 0.96) else { return }
            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: jpegData, options: nil)
                if let rawData = rawData {
                    let opts = PHAssetResourceCreationOptions()
                    opts.shouldMoveFile = false
                    request.addResource(with: .alternatePhoto, data: rawData, options: opts)
                }
                if let videoURL = videoURL {
                    let opts = PHAssetResourceCreationOptions()
                    opts.shouldMoveFile = false
                    request.addResource(with: .pairedVideo, fileURL: videoURL, options: opts)
                }
            }) { [weak self] success, error in
                DispatchQueue.main.async {
                    if success {
                        SoundAndHapticsManager.shared.notifySuccess()
                        self?.systemPhotoLibrary.reloadAssets()
                        if rawData != nil { self?.showBanner("已保存 RAW + 成品图至本机相册") }
                        else if videoURL != nil { self?.showBanner("已保存 Live Art 至本机相册") }
                        else { self?.showBanner("已保存至本机相册") }
                    } else {
                        // If pairedVideo fails due to missing Live Photo metadata, save image + standalone video
                        if let videoURL = videoURL {
                            self?.saveImageAndStandaloneVideo(jpegData: jpegData, videoURL: videoURL)
                        } else {
                            self?.showBanner("保存失败：\(error?.localizedDescription ?? "未知错误")")
                        }
                    }
                }
            }
        }
    }

    private func saveImageAndStandaloneVideo(jpegData: Data, videoURL: URL) {
        PHPhotoLibrary.shared().performChanges({
            let imgReq = PHAssetCreationRequest.forAsset()
            imgReq.addResource(with: .photo, data: jpegData, options: nil)
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: videoURL)
        }) { [weak self] ok, _ in
            DispatchQueue.main.async {
                self?.showBanner(ok ? "已保存成品图 + 3s 动态视频" : "相册保存失败")
            }
        }
    }

    func showBanner(_ text: String) {
        DispatchQueue.main.async {
            self.statusBanner = text
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
                if self?.statusBanner == text { self?.statusBanner = nil }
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
            if abs(isoNow - currentISO) > 6 || abs(shutterNow - currentShutter) > 0.0025 {
                DispatchQueue.main.async {
                    self.currentISO = isoNow
                    self.currentShutter = shutterNow
                }
            }
        }

        let rawCI = CIImage(cvPixelBuffer: pixelBuffer)
        let frameIsLandscape = rawCI.extent.width > rawCI.extent.height
        let cropped = pipeline.crop(rawCI, bodyMode: bodyMode, x2dAspect: x2dAspect, isLandscape: frameIsLandscape)

        // Feed LUNA.FR Vision assistant
        if framingAssistant.isEnabled {
            let approxBrightness = max(0.05, min(0.95, 1.0 / (1.0 + Double(currentISO) * currentShutter * 6.0)))
            framingAssistant.analyze(ciImage: cropped, brightnessHint: approxBrightness)
        }

        // Collect HQ frames
        if isCollectingHQ && hqFramesBuffer.count < 4 {
            hqFramesBuffer.append(cropped)
        }

        // Collect Night ART frames
        if isRecordingNightArt {
            nightArtAccum = pipeline.accumulateNightArt(
                base: nightArtAccum,
                newFrame: cropped,
                frameIndex: nightArtFrameCount,
                lightTrailMode: nightArtLightTrails
            )
            nightArtFrameCount += 1
            let progress = min(1.0, Double(nightArtFrameCount) / Double(nightArtTargetFrames))
            DispatchQueue.main.async { self.nightArtProgress = progress }
            if nightArtFrameCount >= nightArtTargetFrames {
                DispatchQueue.main.async { self.finishNightArtEarly() }
            }
        }

        // Collect XPAN Panorama sweep frames (~3.5 fps, capped at 14 frames)
        if isRecordingPano {
            let now = CFAbsoluteTimeGetCurrent()
            if now - lastPanoCaptureTime >= 0.28 && panoFrames.count < 14 {
                lastPanoCaptureTime = now
                let hdr = pipeline.applyLunaAIHDR(to: cropped, enabled: aiHDREnabled, isPreview: true)
                let styled = pipeline.applyPreset(selectedPreset, intensity: presetIntensity, to: hdr)
                panoFrames.append(styled)
                let count = panoFrames.count
                DispatchQueue.main.async { self.panoFrameCount = count }
                if count >= 14 {
                    DispatchQueue.main.async { self.finishXPANPanorama() }
                }
            }
        }

        // Live preview pipeline (LUNA.4I HDR -> Aperture Starburst -> Preset/LUT)
        var processed: CIImage
        if isRecordingNightArt, let accum = nightArtAccum {
            processed = pipeline.applyPreset(selectedPreset, intensity: presetIntensity, to: accum)
        } else {
            let hdr = pipeline.applyLunaAIHDR(to: cropped, enabled: aiHDREnabled, isPreview: true)
            let star = pipeline.applyApertureStarburst(to: hdr, stop: apertureStop, isPreview: true)
            processed = pipeline.applyPreset(selectedPreset, intensity: presetIntensity, to: star)
        }

        // Record Live Art 3-second video stream
        if isRecordingLiveClip {
            let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            appendLiveArtFrame(processed, pts: pts)
        }

        // Double exposure ghost overlay
        if isAwaitingSecondExposure, let first = firstExposureImage {
            processed = pipeline.blendDoubleExposure(base: first, overlay: processed, blend: doubleExposureBlend)
        }

        previewStateLock.lock()
        latestPreviewFrame = processed
        let handler = onPreviewFrame
        previewStateLock.unlock()
        handler?(processed)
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
        guard error == nil,
              let jpegData = processedTempData,
              let ciRaw = CIImage(data: jpegData, options: [.applyOrientationProperty: true]),
              let meta = pendingMeta else {
            DispatchQueue.main.async { self.isCapturing = false }
            return
        }

        workQueue.async { [weak self] in
            guard let self else { return }
            defer { DispatchQueue.main.async { self.isCapturing = false } }

            let frameIsLandscape = ciRaw.extent.width > ciRaw.extent.height
            let cropped = self.pipeline.crop(ciRaw, bodyMode: meta.bodyMode, x2dAspect: meta.x2dAspect, isLandscape: frameIsLandscape)
            let hdr = self.pipeline.applyLunaAIHDR(to: cropped, enabled: meta.isAIHDR, isPreview: false)
            let star = self.pipeline.applyApertureStarburst(to: hdr, stop: self.apertureStop, isPreview: false)
            var styled = self.pipeline.applyPreset(self.selectedPreset, intensity: self.presetIntensity, to: star)

            if meta.shootingMode == .up {
                styled = self.pipeline.applySuperResolution(styled, bodyMode: meta.bodyMode, x2dAspect: meta.x2dAspect)
            }

            if meta.shootingMode == .doubleExposure {
                if self.firstExposureImage == nil {
                    DispatchQueue.main.async {
                        self.firstExposureImage = styled
                        self.isAwaitingSecondExposure = true
                        self.showBanner("第 1 张已锁定，请拍摄第 2 张合成")
                    }
                    return
                } else if let first = self.firstExposureImage {
                    let blended = self.pipeline.blendDoubleExposure(base: first, overlay: styled, blend: self.doubleExposureBlend)
                    DispatchQueue.main.async {
                        self.firstExposureImage = nil
                        self.isAwaitingSecondExposure = false
                    }
                    self.finalizeAndSave(ciImage: blended, meta: meta, rawData: nil, videoURL: nil)
                    return
                }
            }

            self.finalizeAndSave(ciImage: styled, meta: meta, rawData: self.rawTempData, videoURL: nil)
        }
    }
}
