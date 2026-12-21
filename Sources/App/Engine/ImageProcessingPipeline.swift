import Foundation
import CoreImage
import CoreImage.CIFilterBuiltins
import Metal
import UIKit

/// Metal-backed Core Image & CoreGraphics pipeline powering:
/// - LUNA.4I AI HDR (highlight protection, shadow lift, shadow denoise)
/// - 60 FPS Optical Aperture Starburst (f/1.48–f/4.0, 6–12 rays)
/// - 19 Built-in Film & Color Presets + Custom 3D `.cube` LUTs
/// - LUNA UP / Zoom SR Super-Resolution
/// - Multi-frame HQ Blending, Night ART Accumulation, Double Exposure, XPAN Panorama Stitching
/// - 10 Watermark & Holiday Frame Styles (Hasselblad Classic, XPAN Cinema, EXIF Bar, LUNA, 5 Noel)
final class ImageProcessingPipeline {
    let device: MTLDevice?
    let ciContext: CIContext

    private var lutCache: [String: ParsedCubeLUT] = [:]
    private let cacheLock = NSLock()

    init() {
        let mtl = MTLCreateSystemDefaultDevice()
        self.device = mtl
        if let mtl = mtl {
            self.ciContext = CIContext(
                mtlDevice: mtl,
                options: [
                    .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedSRGB) as Any,
                    .cacheIntermediates: false
                ]
            )
        } else {
            self.ciContext = CIContext(options: [.useSoftwareRenderer: false])
        }
    }

    func preloadLUT(filename: String) throws -> ParsedCubeLUT {
        let url = CubeLUTParser.fileURL(for: filename)
        let parsed = try CubeLUTParser.parse(url: url)
        cacheLock.lock()
        lutCache[filename] = parsed
        cacheLock.unlock()
        return parsed
    }

    func evictLUT(filename: String) {
        cacheLock.lock()
        lutCache.removeValue(forKey: filename)
        cacheLock.unlock()
    }

    // MARK: - Cropping

    func crop(_ image: CIImage, bodyMode: CameraBodyMode, x2dAspect: X2DAspectRatio, isLandscape: Bool = false) -> CIImage {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return image }

        let targetRatio: CGFloat = (bodyMode == .xpan) ? (65.0 / 24.0) : x2dAspect.outputAspectRatio(isLandscape: isLandscape)
        let currentRatio = extent.width / extent.height

        var cropRect = extent
        if currentRatio > targetRatio {
            let newWidth = extent.height * targetRatio
            cropRect = CGRect(
                x: extent.midX - newWidth / 2.0,
                y: extent.minY,
                width: newWidth,
                height: extent.height
            )
        } else {
            let newHeight = extent.width / targetRatio
            cropRect = CGRect(
                x: extent.minX,
                y: extent.midY - newHeight / 2.0,
                width: extent.width,
                height: newHeight
            )
        }

        let integral = cropRect.integral
        return image
            .cropped(to: integral)
            .transformed(by: CGAffineTransform(translationX: -integral.origin.x, y: -integral.origin.y))
    }

    // MARK: - LUNA.4I AI HDR

    /// Multi-tone highlight recovery + shadow lift + subtle shadow denoising so bright bulbs,
    /// white-paper text, and deep shadows retain clean texture across XPAN & X2D II modes.
    func applyLunaAIHDR(to input: CIImage, enabled: Bool, isPreview: Bool) -> CIImage {
        guard enabled else { return input }

        let hs = CIFilter.highlightShadowAdjust()
        hs.inputImage = input
        hs.highlightAmount = 0.78   // Pull down blown bulbs & bright sky
        hs.shadowAmount = 0.24      // Open shadow details naturally
        hs.radius = isPreview ? 1.5 : 3.0

        var output = hs.outputImage ?? input

        // Gentle clarity curve to preserve white-on-text contrast
        let curve = CIFilter.toneCurve()
        curve.inputImage = output
        curve.point0 = CGPoint(x: 0.0, y: 0.0)
        curve.point1 = CGPoint(x: 0.22, y: 0.25)
        curve.point2 = CGPoint(x: 0.50, y: 0.51)
        curve.point3 = CGPoint(x: 0.78, y: 0.78)
        curve.point4 = CGPoint(x: 1.0, y: 0.99)
        output = curve.outputImage ?? output

        // Shadow AI-style noise reduction on full-resolution captures (skip heavy pass on 60fps preview)
        if !isPreview {
            let nr = CIFilter.noiseReduction()
            nr.inputImage = output
            nr.noiseLevel = 0.015
            nr.sharpness = 0.45
            output = nr.outputImage ?? output
        }

        return output.cropped(to: input.extent)
    }

    // MARK: - Optical Aperture Starburst (f/1.48–f/4.0, 6–12 rays)

    func applyApertureStarburst(to input: CIImage, stop: ApertureStop, isPreview: Bool) -> CIImage {
        guard stop != .off, stop.rays > 0 else { return input }
        let extent = input.extent
        guard extent.width > 16, extent.height > 16 else { return input }

        // Downscale specular pass so preview easily runs at 60 FPS
        let passScale: CGFloat = isPreview ? 0.35 : 0.55
        let small = input.transformed(by: CGAffineTransform(scaleX: passScale, y: passScale))

        // Isolate specular bright points (streetlamps, bulbs, reflections)
        let threshold = CIFilter.colorMatrix()
        threshold.inputImage = small
        let gain: CGFloat = 3.2
        let bias: CGFloat = -2.45
        threshold.rVector = CIVector(x: gain, y: 0, z: 0, w: 0)
        threshold.gVector = CIVector(x: 0, y: gain, z: 0, w: 0)
        threshold.bVector = CIVector(x: 0, y: 0, z: gain, w: 0)
        threshold.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
        threshold.biasVector = CIVector(x: bias, y: bias, z: bias, w: 0)

        let clamp = CIFilter.colorClamp()
        clamp.inputImage = threshold.outputImage ?? small
        clamp.minComponents = CIVector(x: 0, y: 0, z: 0, w: 0)
        clamp.maxComponents = CIVector(x: 1, y: 1, z: 1, w: 1)
        guard let highlights = clamp.outputImage?.cropped(to: small.extent) else { return input }

        // Pair count: 6 rays -> 3 axes, 8 rays -> 4 axes, 12 rays -> 6 axes
        let axisCount = max(3, stop.rays / 2)
        let rayRadius = Float((isPreview ? 18.0 : 42.0) * (0.75 + 0.35 * stop.starburstIntensity))

        var starAccum: CIImage?
        for i in 0..<axisCount {
            let angle = Float(i) * Float.pi / Float(axisCount)
            let blur = CIFilter.motionBlur()
            blur.inputImage = highlights
            blur.radius = rayRadius
            blur.angle = angle
            if let blurred = blur.outputImage?.cropped(to: small.extent) {
                if let existing = starAccum {
                    let add = CIFilter.additionCompositing()
                    add.inputImage = blurred
                    add.backgroundImage = existing
                    starAccum = add.outputImage?.cropped(to: small.extent)
                } else {
                    starAccum = blurred
                }
            }
        }

        // Soft optical halation glow around f/1.48–f/2.0
        if stop == .f148 || stop == .f20 {
            let bloom = CIFilter.bloom()
            bloom.inputImage = highlights
            bloom.intensity = stop == .f148 ? 0.55 : 0.35
            bloom.radius = isPreview ? 8.0 : 18.0
            if let bloomed = bloom.outputImage?.cropped(to: small.extent) {
                let add = CIFilter.additionCompositing()
                add.inputImage = bloomed
                add.backgroundImage = starAccum ?? highlights
                starAccum = add.outputImage?.cropped(to: small.extent)
            }
        }

        guard let starSmall = starAccum else { return input }

        // Attenuate rays smoothly by aperture strength
        let atten = CIFilter.colorMatrix()
        atten.inputImage = starSmall
        let mult = CGFloat(stop.starburstIntensity * (0.72 / Double(axisCount) * 2.2))
        atten.rVector = CIVector(x: mult, y: 0, z: 0, w: 0)
        atten.gVector = CIVector(x: 0, y: mult * 0.96, z: 0, w: 0)
        atten.bVector = CIVector(x: 0, y: 0, z: mult * 0.88, w: 0)
        atten.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)

        guard let weighted = atten.outputImage else { return input }
        let upscaled = weighted
            .transformed(by: CGAffineTransform(scaleX: 1.0 / passScale, y: 1.0 / passScale))
            .cropped(to: extent)

        let screen = CIFilter.screenBlendMode()
        screen.inputImage = upscaled
        screen.backgroundImage = input
        return screen.outputImage?.cropped(to: extent) ?? input
    }

    // MARK: - 19 Built-in Film Presets + Custom 3D LUT

    func applyPreset(_ preset: FilmPreset, intensity: Double, to input: CIImage) -> CIImage {
        let clamped = max(0.0, min(1.0, intensity))
        guard clamped > 0.001, preset != .original else { return input }

        let styled: CIImage
        switch preset {
        case .hassleCinema: styled = applyHassleCinema(input)
        case .vibrant: styled = applyVibrant(input)
        case .realColor: styled = applyRealColor(input)
        case .original: styled = input
        case .natural: styled = applyNatural(input)
        case .portrait: styled = applyPortrait(input)
        case .landscape: styled = applyLandscape(input)
        case .xpanChrome: styled = applyXPANChrome(input)
        case .goldenHour: styled = applyGoldenHour(input)
        case .mono: styled = applyMono(input)
        case .fujiFilm: styled = applyFujiFilm(input)
        case .leicaM9: styled = applyLeicaM9(input)
        case .vivoZeiss: styled = applyVivoZeiss(input)
        case .vivoFilm: styled = applyVivoFilm(input)
        case .portra400: styled = applyPortra400(input)
        case .ektar100: styled = applyEktar100(input)
        case .velvia50: styled = applyVelvia50(input)
        case .triX400: styled = applyTriX400(input)
        case .cinestill800T: styled = applyCinestill800T(input)
        case .customLUT(_, let filename): styled = applyCustomLUT(filename: filename, to: input)
        }

        if clamped >= 0.999 {
            return styled.cropped(to: input.extent)
        }

        let alpha = CIFilter.colorMatrix()
        alpha.inputImage = styled
        alpha.aVector = CIVector(x: 0, y: 0, z: 0, w: CGFloat(clamped))

        let composite = CIFilter.sourceOverCompositing()
        composite.inputImage = alpha.outputImage ?? styled
        composite.backgroundImage = input
        return composite.outputImage?.cropped(to: input.extent) ?? styled
    }

    // MARK: - LUNA UP / Zoom SR Super-Resolution

    /// Safely upscales capture with Lanczos resampling, detail sharpening, and shadow denoise.
    /// Respects device RAM so 4:3 X2D II / XPAN never causes out-of-memory crashes.
    func applySuperResolution(_ input: CIImage, bodyMode: CameraBodyMode, x2dAspect: X2DAspectRatio) -> CIImage {
        let extent = input.extent
        let ramGB = Double(ProcessInfo.processInfo.physicalMemory) / (1024 * 1024 * 1024)
        // Target max long edge safely based on RAM
        let maxLongEdge: CGFloat
        if bodyMode == .x2d && x2dAspect == .ratio4x3 {
            maxLongEdge = ramGB >= 5.5 ? 7680 : 6000
        } else {
            maxLongEdge = ramGB >= 5.5 ? 7200 : 5400
        }
        let currentLong = max(extent.width, extent.height, 1)
        let scale = min(max(1.5, maxLongEdge / currentLong), 2.2)

        let lanczos = CIFilter.lanczosScaleTransform()
        lanczos.inputImage = input
        lanczos.scale = Float(scale)
        lanczos.aspectRatio = 1.0

        guard var out = lanczos.outputImage else { return input }

        let nr = CIFilter.noiseReduction()
        nr.inputImage = out
        nr.noiseLevel = 0.014
        nr.sharpness = 0.52
        out = nr.outputImage ?? out

        let sharpen = CIFilter.unsharpMask()
        sharpen.inputImage = out
        sharpen.radius = 1.35
        sharpen.intensity = 0.42
        return (sharpen.outputImage ?? out).cropped(to: out.extent)
    }

    // MARK: - Multi-Frame HQ Blending

    func blendMultiFrameHQ(_ frames: [CIImage]) -> CIImage? {
        guard let first = frames.first else { return nil }
        guard frames.count > 1 else { return first }

        var accum = first
        for (idx, frame) in frames.dropFirst().enumerated() {
            let weight = CGFloat(1.0 / Double(idx + 2))
            let align = frame.transformed(by: CGAffineTransform(
                translationX: first.extent.minX - frame.extent.minX,
                y: first.extent.minY - frame.extent.minY
            )).cropped(to: first.extent)

            let alpha = CIFilter.colorMatrix()
            alpha.inputImage = align
            alpha.aVector = CIVector(x: 0, y: 0, z: 0, w: weight)

            let comp = CIFilter.sourceOverCompositing()
            comp.inputImage = alpha.outputImage ?? align
            comp.backgroundImage = accum
            accum = comp.outputImage?.cropped(to: first.extent) ?? accum
        }

        let sharpen = CIFilter.sharpenLuminance()
        sharpen.inputImage = accum
        sharpen.sharpness = 0.35
        return sharpen.outputImage?.cropped(to: first.extent) ?? accum
    }

    // MARK: - Night ART Long-Exposure Accumulation

    func accumulateNightArt(base: CIImage?, newFrame: CIImage, frameIndex: Int, lightTrailMode: Bool) -> CIImage {
        guard let base else { return newFrame }
        let target = base.extent
        let aligned = newFrame
            .transformed(by: CGAffineTransform(translationX: target.minX - newFrame.extent.minX, y: target.minY - newFrame.extent.minY))
            .cropped(to: target)

        if lightTrailMode {
            let lighten = CIFilter.lightenBlendMode()
            lighten.inputImage = aligned
            lighten.backgroundImage = base
            return lighten.outputImage?.cropped(to: target) ?? base
        } else {
            let weight = CGFloat(1.0 / Double(max(2, frameIndex + 1)))
            let alpha = CIFilter.colorMatrix()
            alpha.inputImage = aligned
            alpha.aVector = CIVector(x: 0, y: 0, z: 0, w: weight)
            let comp = CIFilter.sourceOverCompositing()
            comp.inputImage = alpha.outputImage ?? aligned
            comp.backgroundImage = base
            return comp.outputImage?.cropped(to: target) ?? base
        }
    }

    // MARK: - Double Exposure Blending

    func blendDoubleExposure(base: CIImage, overlay: CIImage, blend: DoubleExposureBlend) -> CIImage {
        let targetExtent = base.extent
        let scaleX = targetExtent.width / max(overlay.extent.width, 1)
        let scaleY = targetExtent.height / max(overlay.extent.height, 1)
        let aligned = overlay
            .transformed(by: CGAffineTransform(translationX: -overlay.extent.minX, y: -overlay.extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
            .transformed(by: CGAffineTransform(translationX: targetExtent.minX, y: targetExtent.minY))

        let blended: CIImage
        switch blend {
        case .screen:
            let f = CIFilter.screenBlendMode()
            f.inputImage = aligned
            f.backgroundImage = base
            blended = f.outputImage?.cropped(to: targetExtent) ?? base
        case .softLight:
            let f = CIFilter.softLightBlendMode()
            f.inputImage = aligned
            f.backgroundImage = base
            blended = f.outputImage?.cropped(to: targetExtent) ?? base
        case .multiply:
            let f = CIFilter.multiplyBlendMode()
            f.inputImage = aligned
            f.backgroundImage = base
            blended = f.outputImage?.cropped(to: targetExtent) ?? base
        }

        let tone = CIFilter.colorControls()
        tone.inputImage = blended
        tone.contrast = blend == .multiply ? 1.15 : 1.07
        tone.brightness = blend == .screen ? -0.03 : 0.02
        return tone.outputImage?.cropped(to: targetExtent) ?? blended
    }

    // MARK: - XPAN Panorama Horizontal Stitcher

    /// Smoothly stitches horizontal sweep slices captured during gyro-guided XPAN Pano mode.
    func stitchXPANPanorama(frames: [CIImage]) -> UIImage? {
        guard !frames.isEmpty else { return nil }
        let uiFrames = frames.compactMap { renderUIImage(from: $0) }
        guard !uiFrames.isEmpty else { return nil }
        if uiFrames.count == 1 { return uiFrames[0] }

        // Each frame contributes its center vertical band for low-distortion panorama stitching
        let targetHeight = min(1400, uiFrames[0].size.height)
        let sliceFrac: CGFloat = max(0.28, min(0.65, 2.2 / CGFloat(uiFrames.count)))
        let overlapFrac: CGFloat = 0.08

        var scaledFrames: [UIImage] = []
        for img in uiFrames {
            let s = targetHeight / max(img.size.height, 1)
            let sz = CGSize(width: round(img.size.width * s), height: targetHeight)
            let r = UIGraphicsImageRenderer(size: sz)
            scaledFrames.append(r.image { _ in img.draw(in: CGRect(origin: .zero, size: sz)) })
        }

        let firstW = scaledFrames[0].size.width
        let stepW = round(firstW * sliceFrac)
        let totalW = round(firstW * 0.5 + stepW * CGFloat(scaledFrames.count - 1) + firstW * 0.5)
        let canvasSize = CGSize(width: min(totalW, 8200), height: targetHeight)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)

        return renderer.image { ctx in
            UIColor.black.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            var cursorX: CGFloat = 0
            for (idx, frame) in scaledFrames.enumerated() {
                if idx == 0 {
                    frame.draw(at: CGPoint(x: 0, y: 0))
                    cursorX = firstW * (0.5 + sliceFrac * 0.5)
                } else {
                    let srcW = frame.size.width
                    let isLast = (idx == scaledFrames.count - 1)
                    let cropW = isLast ? srcW * 0.55 : stepW + srcW * overlapFrac
                    let cropX = max(0, (srcW - cropW) / 2.0)
                    let drawX = max(0, cursorX - srcW * overlapFrac * 0.5)
                    if let cg = frame.cgImage?.cropping(to: CGRect(x: cropX, y: 0, width: cropW, height: targetHeight)) {
                        let sub = UIImage(cgImage: cg)
                        sub.draw(in: CGRect(x: drawX, y: 0, width: cropW, height: targetHeight), blendMode: .normal, alpha: 0.96)
                    }
                    cursorX += stepW
                }
            }
        }
    }

    // MARK: - Rendering

    func renderUIImage(from ciImage: CIImage) -> UIImage? {
        autoreleasepool {
            guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
                return nil
            }
            return UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
        }
    }

    // MARK: - 10 Watermark & Holiday Frame Styles

    func applyWatermark(to image: UIImage, style: WatermarkStyle, meta: CapturedPhotoMeta) -> UIImage {
        guard style != .none else { return image }
        switch style {
        case .none:
            return image
        case .hasselbladClassic:
            return drawClassicFrame(image: image, meta: meta, isDark: false, showBadge: "HASSELBLAD")
        case .xpanCinema:
            return drawXPANCinemaFrame(image: image, meta: meta)
        case .exifBar:
            return drawExifBarFrame(image: image, meta: meta)
        case .lunaBadge:
            return drawLunaBadgeFrame(image: image, meta: meta)
        case .noelBokeh:
            return drawNoelFrame(image: image, meta: meta, theme: .bokeh)
        case .noelSnow:
            return drawNoelFrame(image: image, meta: meta, theme: .snow)
        case .noelPine:
            return drawNoelFrame(image: image, meta: meta, theme: .pine)
        case .noelNordicRed:
            return drawNoelFrame(image: image, meta: meta, theme: .nordicRed)
        case .noelStarlight:
            return drawNoelFrame(image: image, meta: meta, theme: .starlight)
        }
    }

    private func drawClassicFrame(image: UIImage, meta: CapturedPhotoMeta, isDark: Bool, showBadge: String) -> UIImage {
        let imgSize = image.size
        let sidePad = round(imgSize.width * 0.045)
        let topPad = round(imgSize.width * 0.045)
        let bottomH = round(max(imgSize.width * 0.145, imgSize.height * 0.115))
        let canvas = CGSize(width: imgSize.width + sidePad * 2, height: imgSize.height + topPad + bottomH)

        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.0
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: canvas, format: fmt).image { ctx in
            let bg = isDark ? UIColor(white: 0.05, alpha: 1) : UIColor.white
            bg.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvas))
            image.draw(in: CGRect(x: sidePad, y: topPad, width: imgSize.width, height: imgSize.height))

            let barTop = topPad + imgSize.height
            let primary = isDark ? UIColor(white: 0.94, alpha: 1) : UIColor(white: 0.10, alpha: 1)
            let secondary = isDark ? UIColor(white: 0.62, alpha: 1) : UIColor(white: 0.44, alpha: 1)
            let orange = UIColor(red: 1.0, green: 0.416, blue: 0.0, alpha: 1.0)

            let titleFont = UIFont.systemFont(ofSize: max(18, imgSize.width * 0.025), weight: .semibold)
            let exifFont = UIFont.monospacedDigitSystemFont(ofSize: max(13, imgSize.width * 0.016), weight: .regular)
            let bodyWord = meta.bodyMode == .xpan ? "X P A N" : "X 2 D  II"
            let title = NSAttributedString(string: "\(showBadge)   \(bodyWord)", attributes: [.font: titleFont, .foregroundColor: primary])
            let sub = NSAttributedString(string: "\(meta.exifLine)  ·  \(meta.presetName)", attributes: [.font: exifFont, .foregroundColor: secondary])

            let ts = title.size()
            let ss = sub.size()
            let totalH = ts.height + ss.height + titleFont.pointSize * 0.4
            let sy = barTop + (bottomH - totalH) / 2.0

            let aw = max(24, imgSize.width * 0.032)
            let ah = max(2.5, imgSize.width * 0.0028)
            orange.setFill()
            ctx.fill(CGRect(x: (canvas.width - aw) / 2.0, y: sy - ah * 2.4, width: aw, height: ah))
            title.draw(at: CGPoint(x: (canvas.width - ts.width) / 2.0, y: sy))
            sub.draw(at: CGPoint(x: (canvas.width - ss.width) / 2.0, y: sy + ts.height + titleFont.pointSize * 0.4))
        }
    }

    private func drawXPANCinemaFrame(image: UIImage, meta: CapturedPhotoMeta) -> UIImage {
        let imgSize = image.size
        let sidePad = round(imgSize.width * 0.035)
        let topPad = round(imgSize.width * 0.068)
        let bottomH = round(max(imgSize.width * 0.125, imgSize.height * 0.16))
        let canvas = CGSize(width: imgSize.width + sidePad * 2, height: imgSize.height + topPad + bottomH)

        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.0
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: canvas, format: fmt).image { ctx in
            UIColor(red: 0.035, green: 0.035, blue: 0.038, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: canvas))

            // Subtle 35mm film sprocket ticks along top & bottom film borders
            let tickW = max(10, imgSize.width * 0.013)
            let tickH = max(6, topPad * 0.28)
            let step = tickW * 2.4
            UIColor(white: 0.16, alpha: 1).setFill()
            var x = sidePad
            while x + tickW < canvas.width - sidePad {
                let topRect = CGRect(x: x, y: topPad * 0.34, width: tickW, height: tickH)
                let botRect = CGRect(x: x, y: canvas.height - tickH - topPad * 0.28, width: tickW, height: tickH)
                UIBezierPath(roundedRect: topRect, cornerRadius: tickH * 0.25).fill()
                UIBezierPath(roundedRect: botRect, cornerRadius: tickH * 0.25).fill()
                x += step
            }

            image.draw(in: CGRect(x: sidePad, y: topPad, width: imgSize.width, height: imgSize.height))

            let barTop = topPad + imgSize.height
            let orange = UIColor(red: 1.0, green: 0.416, blue: 0.0, alpha: 1.0)
            let titleFont = UIFont.systemFont(ofSize: max(18, imgSize.width * 0.024), weight: .bold)
            let monoFont = UIFont.monospacedDigitSystemFont(ofSize: max(13, imgSize.width * 0.015), weight: .medium)

            let left = NSAttributedString(string: "XPAN 65:24  ·  \(meta.presetName)", attributes: [.font: titleFont, .foregroundColor: UIColor(white: 0.94, alpha: 1)])
            let right = NSAttributedString(string: meta.exifLine, attributes: [.font: monoFont, .foregroundColor: orange])

            let ls = left.size()
            let rs = right.size()
            left.draw(at: CGPoint(x: sidePad + 4, y: barTop + (bottomH - ls.height) / 2.0 - tickH * 0.5))
            right.draw(at: CGPoint(x: canvas.width - sidePad - rs.width - 4, y: barTop + (bottomH - rs.height) / 2.0 - tickH * 0.5))
        }
    }

    private func drawExifBarFrame(image: UIImage, meta: CapturedPhotoMeta) -> UIImage {
        let imgSize = image.size
        let barH = round(max(imgSize.width * 0.095, 76))
        let canvas = CGSize(width: imgSize.width, height: imgSize.height + barH)

        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.0
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: canvas, format: fmt).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvas))
            image.draw(in: CGRect(x: 0, y: 0, width: imgSize.width, height: imgSize.height))

            let barTop = imgSize.height
            let pad = round(imgSize.width * 0.036)
            let mainFont = UIFont.systemFont(ofSize: max(18, imgSize.width * 0.022), weight: .bold)
            let subFont = UIFont.monospacedDigitSystemFont(ofSize: max(13, imgSize.width * 0.0145), weight: .medium)
            let tinyFont = UIFont.systemFont(ofSize: max(11, imgSize.width * 0.0125), weight: .regular)

            let brand = NSAttributedString(string: "H  \(meta.bodyMode.rawValue)", attributes: [.font: mainFont, .foregroundColor: UIColor(white: 0.08, alpha: 1)])
            let subtitle = NSAttributedString(string: "HASSLE KAM CN  ·  \(meta.presetName)", attributes: [.font: tinyFont, .foregroundColor: UIColor(white: 0.45, alpha: 1)])
            brand.draw(at: CGPoint(x: pad, y: barTop + barH * 0.20))
            subtitle.draw(at: CGPoint(x: pad, y: barTop + barH * 0.56))

            // Vertical orange separator
            let divX = canvas.width - round(imgSize.width * 0.38)
            UIColor(red: 1.0, green: 0.416, blue: 0.0, alpha: 1.0).setFill()
            ctx.fill(CGRect(x: divX, y: barTop + barH * 0.24, width: max(2.5, imgSize.width * 0.0025), height: barH * 0.52))

            let exif = NSAttributedString(string: meta.exifLine, attributes: [.font: subFont, .foregroundColor: UIColor(white: 0.12, alpha: 1)])
            let df = DateFormatter()
            df.dateFormat = "yyyy.MM.dd  HH:mm"
            let dateStr = NSAttributedString(string: "\(df.string(from: meta.timestamp))  ·  \(meta.resolutionLabel)", attributes: [.font: tinyFont, .foregroundColor: UIColor(white: 0.50, alpha: 1)])
            exif.draw(at: CGPoint(x: divX + pad * 0.55, y: barTop + barH * 0.24))
            dateStr.draw(at: CGPoint(x: divX + pad * 0.55, y: barTop + barH * 0.56))
        }
    }

    private func drawLunaBadgeFrame(image: UIImage, meta: CapturedPhotoMeta) -> UIImage {
        let imgSize = image.size
        let side = round(imgSize.width * 0.04)
        let bot = round(max(imgSize.width * 0.135, imgSize.height * 0.11))
        let canvas = CGSize(width: imgSize.width + side * 2, height: imgSize.height + side + bot)

        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.0
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: canvas, format: fmt).image { ctx in
            // Deep moss-slate architectural backdrop
            let bg = UIColor(red: 0.09, green: 0.115, blue: 0.10, alpha: 1.0)
            bg.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvas))

            image.draw(in: CGRect(x: side, y: side, width: imgSize.width, height: imgSize.height))

            let barTop = side + imgSize.height
            let gold = UIColor(red: 0.95, green: 0.81, blue: 0.55, alpha: 1.0)
            let titleFont = UIFont.systemFont(ofSize: max(18, imgSize.width * 0.025), weight: .bold)
            let subFont = UIFont.monospacedDigitSystemFont(ofSize: max(12, imgSize.width * 0.014), weight: .regular)

            let mark = NSAttributedString(string: "✦  L U N A . 4 I", attributes: [.font: titleFont, .foregroundColor: gold])
            let sub = NSAttributedString(string: "\(meta.isAIHDR ? "AI HDR  ·  " : "")\(meta.bodyMode.rawValue)  ·  \(meta.exifLine)  ·  \(meta.presetName)", attributes: [.font: subFont, .foregroundColor: UIColor(white: 0.78, alpha: 1)])
            let ms = mark.size()
            let ss = sub.size()
            let total = ms.height + ss.height + titleFont.pointSize * 0.35
            let sy = barTop + (bot - total) / 2.0
            mark.draw(at: CGPoint(x: (canvas.width - ms.width) / 2.0, y: sy))
            sub.draw(at: CGPoint(x: (canvas.width - ss.width) / 2.0, y: sy + ms.height + titleFont.pointSize * 0.35))
        }
    }

    private enum NoelFrameTheme {
        case bokeh, snow, pine, nordicRed, starlight
    }

    private func drawNoelFrame(image: UIImage, meta: CapturedPhotoMeta, theme: NoelFrameTheme) -> UIImage {
        let imgSize = image.size
        let side = round(imgSize.width * 0.05)
        let top = round(imgSize.width * 0.05)
        let bot = round(max(imgSize.width * 0.16, imgSize.height * 0.13))
        let canvas = CGSize(width: imgSize.width + side * 2, height: imgSize.height + top + bot)

        let bgColor: UIColor
        let textPrimary: UIColor
        let textSecondary: UIColor
        let accent: UIColor
        let badgeTitle: String

        switch theme {
        case .bokeh:
            bgColor = UIColor(red: 0.07, green: 0.10, blue: 0.15, alpha: 1)
            textPrimary = UIColor(red: 0.99, green: 0.94, blue: 0.84, alpha: 1)
            textSecondary = UIColor(red: 0.86, green: 0.78, blue: 0.65, alpha: 0.85)
            accent = UIColor(red: 0.97, green: 0.76, blue: 0.38, alpha: 1)
            badgeTitle = "NOEL BOKEH  ·  圣诞彩晕"
        case .snow:
            bgColor = UIColor(red: 0.93, green: 0.96, blue: 0.98, alpha: 1)
            textPrimary = UIColor(red: 0.13, green: 0.19, blue: 0.26, alpha: 1)
            textSecondary = UIColor(red: 0.38, green: 0.46, blue: 0.55, alpha: 1)
            accent = UIColor(red: 0.40, green: 0.62, blue: 0.78, alpha: 1)
            badgeTitle = "WINTER SNOW  ·  冬日落雪"
        case .pine:
            bgColor = UIColor(red: 0.10, green: 0.21, blue: 0.15, alpha: 1)
            textPrimary = UIColor(red: 0.96, green: 0.93, blue: 0.86, alpha: 1)
            textSecondary = UIColor(red: 0.78, green: 0.84, blue: 0.76, alpha: 0.85)
            accent = UIColor(red: 0.85, green: 0.28, blue: 0.27, alpha: 1)
            badgeTitle = "PINE & BERRY  ·  松枝红果"
        case .nordicRed:
            bgColor = UIColor(red: 0.50, green: 0.11, blue: 0.13, alpha: 1)
            textPrimary = UIColor(red: 0.99, green: 0.94, blue: 0.85, alpha: 1)
            textSecondary = UIColor(red: 0.95, green: 0.84, blue: 0.68, alpha: 0.85)
            accent = UIColor(red: 0.96, green: 0.80, blue: 0.47, alpha: 1)
            badgeTitle = "NORDIC NOEL  ·  北欧红韵"
        case .starlight:
            bgColor = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1)
            textPrimary = UIColor(red: 0.95, green: 0.83, blue: 0.55, alpha: 1)
            textSecondary = UIColor(white: 0.72, alpha: 1)
            accent = UIColor(red: 0.95, green: 0.83, blue: 0.55, alpha: 1)
            badgeTitle = "STARLIGHT 8.0  ·  星芒金夜"
        }

        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.0
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: canvas, format: fmt).image { ctx in
            let cg = ctx.cgContext
            bgColor.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvas))

            // Festive procedural ornaments on the frame border
            srand48(42 + theme.hashValue)
            switch theme {
            case .bokeh:
                let bokehColors = [
                    UIColor(red: 0.98, green: 0.80, blue: 0.40, alpha: 0.22),
                    UIColor(red: 0.88, green: 0.30, blue: 0.32, alpha: 0.18),
                    UIColor(red: 0.42, green: 0.82, blue: 0.60, alpha: 0.16),
                    UIColor(red: 1.0, green: 0.94, blue: 0.80, alpha: 0.15)
                ]
                for i in 0..<24 {
                    let r = CGFloat(24 + drand48() * Double(imgSize.width * 0.055))
                    let cx = CGFloat(drand48()) * canvas.width
                    let cy = i < 8 ? CGFloat(drand48()) * top : (top + imgSize.height + CGFloat(drand48()) * bot)
                    bokehColors[i % bokehColors.count].setFill()
                    cg.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                }
            case .snow:
                UIColor.white.withAlphaComponent(0.9).setFill()
                for i in 0..<36 {
                    let r = CGFloat(3 + drand48() * 7)
                    let cx = CGFloat(drand48()) * canvas.width
                    let cy = i < 14 ? CGFloat(drand48()) * top : (top + imgSize.height + CGFloat(drand48()) * bot)
                    cg.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                }
            case .pine:
                // Corner berries & gold hairline
                accent.setFill()
                let br = max(5, imgSize.width * 0.008)
                for pt in [(side * 0.55, top * 0.55), (side * 0.72, top * 0.65), (canvas.width - side * 0.55, top * 0.55), (canvas.width - side * 0.72, top * 0.65)] {
                    cg.fillEllipse(in: CGRect(x: pt.0 - br, y: pt.1 - br, width: br * 2, height: br * 2))
                }
                UIColor(red: 0.90, green: 0.78, blue: 0.50, alpha: 0.45).setStroke()
                cg.setLineWidth(max(1.5, imgSize.width * 0.002))
                cg.stroke(CGRect(x: side * 0.42, y: top * 0.42, width: canvas.width - side * 0.84, height: canvas.height - top * 0.84))
            case .nordicRed, .starlight:
                accent.withAlphaComponent(0.55).setStroke()
                cg.setLineWidth(max(1.5, imgSize.width * 0.0022))
                cg.stroke(CGRect(x: side * 0.45, y: top * 0.45, width: canvas.width - side * 0.9, height: canvas.height - top * 0.9))
                accent.withAlphaComponent(0.65).setFill()
                for i in 0..<18 {
                    let r = CGFloat(2.2 + drand48() * 4.5)
                    let cx = CGFloat(drand48()) * canvas.width
                    let cy = i < 7 ? CGFloat(drand48()) * top : (top + imgSize.height + CGFloat(drand48()) * bot)
                    cg.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                }
            }

            // Inner border + photo
            let photoRect = CGRect(x: side, y: top, width: imgSize.width, height: imgSize.height)
            image.draw(in: photoRect)
            accent.withAlphaComponent(0.35).setStroke()
            cg.setLineWidth(max(1, imgSize.width * 0.0016))
            cg.stroke(photoRect)

            // Typography
            let barTop = top + imgSize.height
            let titleFont = UIFont.systemFont(ofSize: max(18, imgSize.width * 0.025), weight: .semibold)
            let exifFont = UIFont.monospacedDigitSystemFont(ofSize: max(13, imgSize.width * 0.015), weight: .regular)

            let titleStr = NSAttributedString(string: "✦  \(badgeTitle)  ✦", attributes: [.font: titleFont, .foregroundColor: textPrimary])
            let subStr = NSAttributedString(string: "Hassle Kam 8.0 Noel  ·  \(meta.exifLine)  ·  \(meta.presetName)", attributes: [.font: exifFont, .foregroundColor: textSecondary])
            let ts = titleStr.size()
            let ss = subStr.size()
            let totalH = ts.height + ss.height + titleFont.pointSize * 0.4
            let sy = barTop + (bot - totalH) / 2.0

            titleStr.draw(at: CGPoint(x: (canvas.width - ts.width) / 2.0, y: sy))
            subStr.draw(at: CGPoint(x: (canvas.width - ss.width) / 2.0, y: sy + ts.height + titleFont.pointSize * 0.4))
        }
    }

    // MARK: - 19 Color Recipes

    private func colorControls(_ input: CIImage, contrast: Float = 1, saturation: Float = 1, brightness: Float = 0) -> CIImage {
        let f = CIFilter.colorControls()
        f.inputImage = input
        f.contrast = contrast
        f.saturation = saturation
        f.brightness = brightness
        return f.outputImage ?? input
    }

    private func tempTint(_ input: CIImage, targetTemp: CGFloat, targetTint: CGFloat = 0) -> CIImage {
        let f = CIFilter.temperatureAndTint()
        f.inputImage = input
        f.neutral = CIVector(x: 6500, y: 0)
        f.targetNeutral = CIVector(x: targetTemp, y: targetTint)
        return f.outputImage ?? input
    }

    private func applyHassleCinema(_ input: CIImage) -> CIImage {
        var o = colorControls(input, contrast: 1.16, saturation: 0.96, brightness: -0.04)
        o = tempTint(o, targetTemp: 6950, targetTint: -4)
        let curve = CIFilter.toneCurve()
        curve.inputImage = o
        curve.point0 = CGPoint(x: 0.0, y: 0.02)
        curve.point1 = CGPoint(x: 0.25, y: 0.22)
        curve.point2 = CGPoint(x: 0.50, y: 0.49)
        curve.point3 = CGPoint(x: 0.78, y: 0.79)
        curve.point4 = CGPoint(x: 1.0, y: 0.96)
        let vig = CIFilter.vignette()
        vig.inputImage = curve.outputImage ?? o
        vig.intensity = 0.42
        vig.radius = 1.6
        return vig.outputImage?.cropped(to: input.extent) ?? input
    }

    private func applyVibrant(_ input: CIImage) -> CIImage {
        let vib = CIFilter.vibrance()
        vib.inputImage = colorControls(input, contrast: 1.08, saturation: 1.24, brightness: 0.01)
        vib.amount = 0.35
        return vib.outputImage?.cropped(to: input.extent) ?? input
    }

    private func applyRealColor(_ input: CIImage) -> CIImage {
        let hs = CIFilter.highlightShadowAdjust()
        hs.inputImage = colorControls(input, contrast: 1.04, saturation: 1.02, brightness: 0.0)
        hs.highlightAmount = 0.90
        hs.shadowAmount = 0.08
        return hs.outputImage?.cropped(to: input.extent) ?? input
    }

    private func applyNatural(_ input: CIImage) -> CIImage {
        let o = tempTint(colorControls(input, contrast: 1.06, saturation: 0.94, brightness: 0.01), targetTemp: 6350, targetTint: 2)
        return o.cropped(to: input.extent)
    }

    private func applyPortrait(_ input: CIImage) -> CIImage {
        var o = tempTint(input, targetTemp: 6050, targetTint: 5)
        o = colorControls(o, contrast: 1.02, saturation: 0.92, brightness: 0.025)
        let hs = CIFilter.highlightShadowAdjust()
        hs.inputImage = o
        hs.highlightAmount = 0.93
        hs.shadowAmount = 0.14
        return hs.outputImage?.cropped(to: input.extent) ?? input
    }

    private func applyLandscape(_ input: CIImage) -> CIImage {
        let o = tempTint(colorControls(input, contrast: 1.12, saturation: 1.10, brightness: 0.0), targetTemp: 6600, targetTint: -2)
        return o.cropped(to: input.extent)
    }

    private func applyXPANChrome(_ input: CIImage) -> CIImage {
        var o = colorControls(input, contrast: 1.14, saturation: 0.84, brightness: -0.01)
        o = tempTint(o, targetTemp: 6750, targetTint: 2)
        let curve = CIFilter.toneCurve()
        curve.inputImage = o
        curve.point0 = CGPoint(x: 0.0, y: 0.03)
        curve.point1 = CGPoint(x: 0.25, y: 0.24)
        curve.point2 = CGPoint(x: 0.50, y: 0.50)
        curve.point3 = CGPoint(x: 0.75, y: 0.77)
        curve.point4 = CGPoint(x: 1.0, y: 0.97)
        return curve.outputImage?.cropped(to: input.extent) ?? input
    }

    private func applyGoldenHour(_ input: CIImage) -> CIImage {
        let o = tempTint(colorControls(input, contrast: 1.06, saturation: 1.08, brightness: 0.01), targetTemp: 5250, targetTint: 8)
        return o.cropped(to: input.extent)
    }

    private func applyMono(_ input: CIImage) -> CIImage {
        let m = CIFilter.photoEffectMono()
        m.inputImage = input
        let o = colorControls(m.outputImage ?? input, contrast: 1.20, saturation: 0, brightness: -0.01)
        let vig = CIFilter.vignette()
        vig.inputImage = o
        vig.intensity = 0.35
        vig.radius = 1.6
        return vig.outputImage?.cropped(to: input.extent) ?? input
    }

    private func applyFujiFilm(_ input: CIImage) -> CIImage {
        var o = colorControls(input, contrast: 1.09, saturation: 1.04, brightness: 0.01)
        let matrix = CIFilter.colorMatrix()
        matrix.inputImage = o
        matrix.rVector = CIVector(x: 0.98, y: 0.01, z: 0.0, w: 0)
        matrix.gVector = CIVector(x: 0.0, y: 1.03, z: 0.02, w: 0)
        matrix.bVector = CIVector(x: 0.0, y: 0.02, z: 1.02, w: 0)
        o = matrix.outputImage ?? o
        return o.cropped(to: input.extent)
    }

    private func applyLeicaM9(_ input: CIImage) -> CIImage {
        var o = colorControls(input, contrast: 1.18, saturation: 1.06, brightness: -0.025)
        let matrix = CIFilter.colorMatrix()
        matrix.inputImage = o
        matrix.rVector = CIVector(x: 1.04, y: 0.0, z: 0.0, w: 0)
        matrix.gVector = CIVector(x: 0.0, y: 1.0, z: 0.0, w: 0)
        matrix.bVector = CIVector(x: 0.0, y: 0.0, z: 0.95, w: 0)
        o = matrix.outputImage ?? o
        let vig = CIFilter.vignette()
        vig.inputImage = o
        vig.intensity = 0.45
        vig.radius = 1.5
        return vig.outputImage?.cropped(to: input.extent) ?? input
    }

    private func applyVivoZeiss(_ input: CIImage) -> CIImage {
        var o = tempTint(input, targetTemp: 6420, targetTint: 2)
        o = colorControls(o, contrast: 1.05, saturation: 0.96, brightness: 0.02)
        let hs = CIFilter.highlightShadowAdjust()
        hs.inputImage = o
        hs.highlightAmount = 0.90
        hs.shadowAmount = 0.12
        let sharp = CIFilter.sharpenLuminance()
        sharp.inputImage = hs.outputImage ?? o
        sharp.sharpness = 0.30
        return sharp.outputImage?.cropped(to: input.extent) ?? input
    }

    private func applyVivoFilm(_ input: CIImage) -> CIImage {
        var o = tempTint(input, targetTemp: 5950, targetTint: -3)
        o = colorControls(o, contrast: 1.10, saturation: 0.88, brightness: 0.01)
        let curve = CIFilter.toneCurve()
        curve.inputImage = o
        curve.point0 = CGPoint(x: 0.0, y: 0.05)
        curve.point1 = CGPoint(x: 0.25, y: 0.25)
        curve.point2 = CGPoint(x: 0.50, y: 0.51)
        curve.point3 = CGPoint(x: 0.78, y: 0.79)
        curve.point4 = CGPoint(x: 1.0, y: 0.96)
        return curve.outputImage?.cropped(to: input.extent) ?? input
    }

    private func applyPortra400(_ input: CIImage) -> CIImage {
        var o = tempTint(input, targetTemp: 5850, targetTint: 6)
        o = colorControls(o, contrast: 0.96, saturation: 1.08, brightness: 0.02)
        let curve = CIFilter.toneCurve()
        curve.inputImage = o
        curve.point0 = CGPoint(x: 0.0, y: 0.04)
        curve.point1 = CGPoint(x: 0.25, y: 0.26)
        curve.point2 = CGPoint(x: 0.50, y: 0.52)
        curve.point3 = CGPoint(x: 0.75, y: 0.77)
        curve.point4 = CGPoint(x: 1.0, y: 0.97)
        return curve.outputImage?.cropped(to: input.extent) ?? input
    }

    private func applyEktar100(_ input: CIImage) -> CIImage {
        var o = tempTint(input, targetTemp: 6150, targetTint: 4)
        o = colorControls(o, contrast: 1.16, saturation: 1.24, brightness: -0.01)
        return o.cropped(to: input.extent)
    }

    private func applyVelvia50(_ input: CIImage) -> CIImage {
        let vib = CIFilter.vibrance()
        vib.inputImage = colorControls(input, contrast: 1.22, saturation: 1.32, brightness: -0.02)
        vib.amount = 0.28
        return vib.outputImage?.cropped(to: input.extent) ?? input
    }

    private func applyTriX400(_ input: CIImage) -> CIImage {
        let noir = CIFilter.photoEffectNoir()
        noir.inputImage = input
        let o = colorControls(noir.outputImage ?? input, contrast: 1.24, saturation: 0, brightness: 0.01)
        return o.cropped(to: input.extent)
    }

    private func applyCinestill800T(_ input: CIImage) -> CIImage {
        var o = tempTint(input, targetTemp: 7600, targetTint: -8)
        o = colorControls(o, contrast: 1.14, saturation: 1.12, brightness: -0.02)
        let bloom = CIFilter.bloom()
        bloom.inputImage = o
        bloom.intensity = 0.24
        bloom.radius = 9.0
        return bloom.outputImage?.cropped(to: input.extent) ?? input
    }

    private func applyCustomLUT(filename: String, to input: CIImage) -> CIImage {
        cacheLock.lock()
        var parsed = lutCache[filename]
        cacheLock.unlock()

        if parsed == nil {
            parsed = try? preloadLUT(filename: filename)
        }
        guard let lut = parsed else { return input }

        let cube = CIFilter.colorCubeWithColorSpace()
        cube.inputImage = input
        cube.cubeDimension = Float(lut.dimension)
        cube.cubeData = lut.cubeData
        cube.colorSpace = CGColorSpace(name: CGColorSpace.sRGB)
        return cube.outputImage?.cropped(to: input.extent) ?? input
    }
}
