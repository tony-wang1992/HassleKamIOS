import Foundation
import CoreImage
import CoreImage.CIFilterBuiltins
import Metal
import UIKit

/// Metal-backed Core Image pipeline for real-time 3D LUTs, film recipes,
/// XPAN/X2D cropping, double exposure blending, and Hasselblad-style watermarks.
final class ImageProcessingPipeline {
    let device: MTLDevice?
    let ciContext: CIContext

    private var lutCache: [URL: ParsedCubeLUT] = [:]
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

    func preloadLUT(url: URL) throws -> ParsedCubeLUT {
        let parsed = try CubeLUTParser.parse(url: url)
        cacheLock.lock()
        lutCache[url] = parsed
        cacheLock.unlock()
        return parsed
    }

    /// Applies the active film preset or 3D `.cube` LUT with adjustable intensity.
    func applyPreset(
        _ preset: FilmPreset,
        intensity: Double,
        to input: CIImage
    ) -> CIImage {
        let clamped = max(0.0, min(1.0, intensity))
        guard clamped > 0.001 else { return input }

        let styled: CIImage
        switch preset {
        case .naturalHNCS:
            styled = applyHNCS(to: input)
        case .xpanMonochrome:
            styled = applyXPANMonochrome(to: input)
        case .portraWarm:
            styled = applyPortraWarm(to: input)
        case .cinestillNight:
            styled = applyCinestill800T(to: input)
        case .classicChrome:
            styled = applyClassicChrome(to: input)
        case .noirContrast:
            styled = applyNoirContrast(to: input)
        case .customLUT(_, let url):
            styled = applyCustomLUT(url: url, to: input)
        }

        if clamped >= 0.999 {
            return styled
        }

        // Blend original and styled image smoothly according to intensity
        let alphaFilter = CIFilter.colorMatrix()
        alphaFilter.inputImage = styled
        alphaFilter.aVector = CIVector(x: 0, y: 0, z: 0, w: CGFloat(clamped))

        let composite = CIFilter.sourceOverCompositing()
        composite.inputImage = alphaFilter.outputImage ?? styled
        composite.backgroundImage = input
        return composite.outputImage?.cropped(to: input.extent) ?? styled
    }

    /// Crops a CIImage centrally to match X2D II (3:4) or XPAN (65:24).
    func crop(_ image: CIImage, for bodyMode: CameraBodyMode) -> CIImage {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return image }

        let targetRatio = bodyMode.outputAspectRatio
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

        return image
            .cropped(to: cropRect.integral)
            .transformed(by: CGAffineTransform(translationX: -cropRect.integral.origin.x, y: -cropRect.integral.origin.y))
    }

    /// Blends two frames for Double Exposure mode (screen + soft balance).
    func blendDoubleExposure(base: CIImage, overlay: CIImage) -> CIImage {
        let targetExtent = base.extent
        let scaleX = targetExtent.width / max(overlay.extent.width, 1)
        let scaleY = targetExtent.height / max(overlay.extent.height, 1)
        let alignedOverlay = overlay
            .transformed(by: CGAffineTransform(translationX: -overlay.extent.minX, y: -overlay.extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
            .transformed(by: CGAffineTransform(translationX: targetExtent.minX, y: targetExtent.minY))

        let screen = CIFilter.screenBlendMode()
        screen.inputImage = alignedOverlay
        screen.backgroundImage = base

        let blended = screen.outputImage?.cropped(to: targetExtent) ?? base

        // Slightly deepen blacks to prevent washed-out highlights
        let tone = CIFilter.colorControls()
        tone.inputImage = blended
        tone.contrast = 1.08
        tone.brightness = -0.03
        return tone.outputImage?.cropped(to: targetExtent) ?? blended
    }

    /// Renders a CIImage to a UIImage.
    func renderUIImage(from ciImage: CIImage) -> UIImage? {
        guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
    }

    /// Adds a Hasselblad X2D II white gallery frame or XPAN cinema black frame with EXIF.
    func applyWatermark(
        to image: UIImage,
        style: WatermarkStyle,
        meta: CapturedPhotoMeta
    ) -> UIImage {
        guard style != .none else { return image }

        let imgSize = image.size
        let isDark = (style == .xpanCinema)

        let sidePad = round(imgSize.width * (isDark ? 0.035 : 0.04))
        let topPad = round(imgSize.width * (isDark ? 0.065 : 0.04))
        let bottomBarHeight = round(max(imgSize.width * 0.14, imgSize.height * 0.11))

        let canvasSize = CGSize(
            width: imgSize.width + sidePad * 2,
            height: imgSize.height + topPad + bottomBarHeight
        )

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        return renderer.image { ctx in
            let bgColor = isDark ? UIColor(red: 0.05, green: 0.05, blue: 0.05, alpha: 1.0) : UIColor.white
            bgColor.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            let photoRect = CGRect(x: sidePad, y: topPad, width: imgSize.width, height: imgSize.height)
            image.draw(in: photoRect)

            let barTop = topPad + imgSize.height
            let primaryColor = isDark ? UIColor(white: 0.94, alpha: 1.0) : UIColor(white: 0.10, alpha: 1.0)
            let secondaryColor = isDark ? UIColor(white: 0.62, alpha: 1.0) : UIColor(white: 0.45, alpha: 1.0)
            let accentOrange = UIColor(red: 1.0, green: 0.416, blue: 0.0, alpha: 1.0)

            let titleFontSize = max(18, imgSize.width * 0.026)
            let exifFontSize = max(14, imgSize.width * 0.017)

            let wordmark = meta.bodyMode == .xpan ? "H A S S L E  K A M   X P A N" : "H A S S L E  K A M   X 2 D  II"
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: titleFontSize, weight: .semibold),
                .foregroundColor: primaryColor
            ]
            let exifAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedDigitSystemFont(ofSize: exifFontSize, weight: .regular),
                .foregroundColor: secondaryColor
            ]

            let titleStr = NSAttributedString(string: wordmark, attributes: titleAttrs)
            let exifStr = NSAttributedString(string: "\(meta.exifLine)  ·  \(meta.presetName)", attributes: exifAttrs)

            let titleSize = titleStr.size()
            let exifSize = exifStr.size()

            let contentHeight = titleSize.height + exifSize.height + (titleFontSize * 0.45)
            let startY = barTop + (bottomBarHeight - contentHeight) / 2.0

            // Draw subtle orange accent bar above the wordmark
            let accentWidth = max(24, imgSize.width * 0.032)
            let accentHeight = max(2.5, imgSize.width * 0.0028)
            accentOrange.setFill()
            ctx.fill(CGRect(
                x: (canvasSize.width - accentWidth) / 2.0,
                y: startY - accentHeight * 2.5,
                width: accentWidth,
                height: accentHeight
            ))

            titleStr.draw(at: CGPoint(
                x: (canvasSize.width - titleSize.width) / 2.0,
                y: startY
            ))

            exifStr.draw(at: CGPoint(
                x: (canvasSize.width - exifSize.width) / 2.0,
                y: startY + titleSize.height + (titleFontSize * 0.45)
            ))
        }
    }

    // MARK: - Film Color Recipes

    /// Hasselblad Natural Color Solution inspired neutral tonal curve & micro-contrast.
    private func applyHNCS(to input: CIImage) -> CIImage {
        let controls = CIFilter.colorControls()
        controls.inputImage = input
        controls.contrast = 1.06
        controls.saturation = 1.05
        controls.brightness = 0.0

        let vibrance = CIFilter.vibrance()
        vibrance.inputImage = controls.outputImage
        vibrance.amount = 0.14

        let highlights = CIFilter.highlightShadowAdjust()
        highlights.inputImage = vibrance.outputImage
        highlights.highlightAmount = 0.92
        highlights.shadowAmount = 0.08

        return highlights.outputImage?.cropped(to: input.extent) ?? input
    }

    /// High-acutance monochrome reminiscent of XPAN 35mm Tri-X / Ilford film.
    private func applyXPANMonochrome(to input: CIImage) -> CIImage {
        let noir = CIFilter.photoEffectMono()
        noir.inputImage = input

        let controls = CIFilter.colorControls()
        controls.inputImage = noir.outputImage
        controls.contrast = 1.22
        controls.brightness = -0.02

        let vignette = CIFilter.vignette()
        vignette.inputImage = controls.outputImage
        vignette.intensity = 0.38
        vignette.radius = 1.6

        return vignette.outputImage?.cropped(to: input.extent) ?? input
    }

    /// Warm golden highlights & soft pastel skin tones.
    private func applyPortraWarm(to input: CIImage) -> CIImage {
        let temp = CIFilter.temperatureAndTint()
        temp.inputImage = input
        temp.neutral = CIVector(x: 6500, y: 0)
        temp.targetNeutral = CIVector(x: 5900, y: 6)

        let controls = CIFilter.colorControls()
        controls.inputImage = temp.outputImage
        controls.contrast = 0.96
        controls.saturation = 1.10
        controls.brightness = 0.02

        let curve = CIFilter.toneCurve()
        curve.inputImage = controls.outputImage
        curve.point0 = CGPoint(x: 0.0, y: 0.04)
        curve.point1 = CGPoint(x: 0.25, y: 0.26)
        curve.point2 = CGPoint(x: 0.50, y: 0.52)
        curve.point3 = CGPoint(x: 0.75, y: 0.77)
        curve.point4 = CGPoint(x: 1.0, y: 0.97)

        return curve.outputImage?.cropped(to: input.extent) ?? input
    }

    /// Tungsten-balanced cool shadows with subtle halation-like highlight roll-off.
    private func applyCinestill800T(to input: CIImage) -> CIImage {
        let temp = CIFilter.temperatureAndTint()
        temp.inputImage = input
        temp.neutral = CIVector(x: 6500, y: 0)
        temp.targetNeutral = CIVector(x: 7600, y: -8)

        let controls = CIFilter.colorControls()
        controls.inputImage = temp.outputImage
        controls.contrast = 1.14
        controls.saturation = 1.12
        controls.brightness = -0.02

        let bloom = CIFilter.bloom()
        bloom.inputImage = controls.outputImage
        bloom.intensity = 0.22
        bloom.radius = 8.0

        return bloom.outputImage?.cropped(to: input.extent) ?? input
    }

    /// Muted saturation with deep shadow contrast and documentary tone.
    private func applyClassicChrome(to input: CIImage) -> CIImage {
        let controls = CIFilter.colorControls()
        controls.inputImage = input
        controls.contrast = 1.12
        controls.saturation = 0.82
        controls.brightness = -0.01

        let temp = CIFilter.temperatureAndTint()
        temp.inputImage = controls.outputImage
        temp.neutral = CIVector(x: 6500, y: 0)
        temp.targetNeutral = CIVector(x: 6200, y: -4)

        return temp.outputImage?.cropped(to: input.extent) ?? input
    }

    /// Dramatic high-contrast black and white.
    private func applyNoirContrast(to input: CIImage) -> CIImage {
        let noir = CIFilter.photoEffectNoir()
        noir.inputImage = input

        let controls = CIFilter.colorControls()
        controls.inputImage = noir.outputImage
        controls.contrast = 1.18
        return controls.outputImage?.cropped(to: input.extent) ?? input
    }

    /// Applies a cached `.cube` 3D LUT via `CIColorCubeWithColorSpace`.
    private func applyCustomLUT(url: URL, to input: CIImage) -> CIImage {
        cacheLock.lock()
        var parsed = lutCache[url]
        cacheLock.unlock()

        if parsed == nil {
            parsed = try? preloadLUT(url: url)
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
