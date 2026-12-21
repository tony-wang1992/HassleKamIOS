import Foundation
import AVFoundation
import CoreGraphics

/// Camera body / aspect ratio modes inspired by Hasselblad X2D II & XPAN.
enum CameraBodyMode: String, CaseIterable, Identifiable {
    case x2d = "X2D II"
    case xpan = "XPAN"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .x2d: return "4:3"
        case .xpan: return "65:24"
        }
    }

    /// Target width / height ratio in portrait or landscape framing.
    /// X2D II uses 3:4 portrait frame; XPAN uses wide 65:24 cinema crop.
    var displayAspectRatio: CGFloat {
        switch self {
        case .x2d: return 3.0 / 4.0
        case .xpan: return 65.0 / 24.0
        }
    }

    /// Output image width / height ratio.
    var outputAspectRatio: CGFloat {
        switch self {
        case .x2d: return 3.0 / 4.0
        case .xpan: return 65.0 / 24.0
        }
    }
}

/// Capture pipeline mode.
enum CaptureMode: String, CaseIterable, Identifiable {
    case standard = "标准"
    case doubleExposure = "双曝"
    case rawCapture = "RAW"

    var id: String { rawValue }
}

/// Built-in film / color presets plus user-imported 3D .cube LUTs.
enum FilmPreset: Identifiable, Equatable, Hashable {
    case naturalHNCS
    case xpanMonochrome
    case portraWarm
    case cinestillNight
    case classicChrome
    case noirContrast
    case customLUT(name: String, url: URL)

    var id: String {
        switch self {
        case .naturalHNCS: return "hncs"
        case .xpanMonochrome: return "xpan_bw"
        case .portraWarm: return "portra"
        case .cinestillNight: return "cinestill"
        case .classicChrome: return "chrome"
        case .noirContrast: return "noir"
        case .customLUT(_, let url): return "lut_\(url.lastPathComponent)"
        }
    }

    var title: String {
        switch self {
        case .naturalHNCS: return "HNCS 自然"
        case .xpanMonochrome: return "XPAN 黑白"
        case .portraWarm: return "Portra 胶片"
        case .cinestillNight: return "800T 夜景"
        case .classicChrome: return "经典负片"
        case .noirContrast: return "高反差黑白"
        case .customLUT(let name, _): return name
        }
    }

    var shortCode: String {
        switch self {
        case .naturalHNCS: return "HNCS"
        case .xpanMonochrome: return "XPAN"
        case .portraWarm: return "P400"
        case .cinestillNight: return "800T"
        case .classicChrome: return "CC"
        case .noirContrast: return "NOIR"
        case .customLUT: return "LUT"
        }
    }

    static var builtInPresets: [FilmPreset] {
        [
            .naturalHNCS,
            .xpanMonochrome,
            .portraWarm,
            .cinestillNight,
            .classicChrome,
            .noirContrast
        ]
    }
}

/// Hasselblad-style frame / watermark styles.
enum WatermarkStyle: String, CaseIterable, Identifiable {
    case none = "无相框"
    case hasselbladClassic = "哈苏经典白框"
    case xpanCinema = "XPAN 电影黑框"

    var id: String { rawValue }
}

/// Active manual parameter dial selection.
enum ManualControlType: String, CaseIterable, Identifiable {
    case ev = "EV"
    case iso = "ISO"
    case shutter = "S"
    case whiteBalance = "WB"
    case focus = "MF"

    var id: String { rawValue }
}

/// Represents a physical or virtual focal-length lens option on the current iPhone.
struct LensOption: Identifiable, Equatable {
    let id: String
    let label: String
    let focalLengthMM: Int
    let deviceType: AVCaptureDevice.DeviceType
    let zoomFactor: CGFloat
}

/// Metadata captured with a photo for EXIF display and watermark rendering.
struct CapturedPhotoMeta {
    let bodyMode: CameraBodyMode
    let focalLengthMM: Int
    let aperture: Double
    let shutterSeconds: Double
    let iso: Int
    let presetName: String
    let timestamp: Date

    var formattedShutter: String {
        if shutterSeconds >= 1.0 {
            return String(format: "%.1fs", shutterSeconds)
        } else if shutterSeconds > 0 {
            let denom = max(1, Int(round(1.0 / shutterSeconds)))
            return "1/\(denom)s"
        } else {
            return "AUTO"
        }
    }

    var exifLine: String {
        String(
            format: "%dmm  f/%.1f  %@  ISO %d",
            focalLengthMM,
            aperture,
            formattedShutter,
            iso
        )
    }
}
