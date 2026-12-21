import Foundation
import CoreGraphics

// MARK: - Camera Body & Aspect

enum CameraBodyMode: String, CaseIterable, Identifiable, Codable {
    case xpan = "XPAN"
    case x2d = "X2D II"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .xpan: return "65:24"
        case .x2d: return "4:3 / 16:9"
        }
    }

    var shortLabel: String {
        switch self {
        case .xpan: return "XPAN 65:24"
        case .x2d: return "X2D II"
        }
    }
}

enum X2DAspectRatio: String, CaseIterable, Identifiable, Codable {
    case ratio4x3 = "4:3"
    case ratio16x9 = "16:9"

    var id: String { rawValue }

    /// Display/output ratio (width / height) adapted for portrait vs landscape shooting.
    func displayAspectRatio(isLandscape: Bool) -> CGFloat {
        switch self {
        case .ratio4x3: return isLandscape ? (4.0 / 3.0) : (3.0 / 4.0)
        case .ratio16x9: return 16.0 / 9.0
        }
    }

    func outputAspectRatio(isLandscape: Bool) -> CGFloat {
        displayAspectRatio(isLandscape: isLandscape)
    }

    /// Portrait display/output ratio (width / height) for backward compatibility.
    var displayAspectRatio: CGFloat {
        displayAspectRatio(isLandscape: false)
    }

    var outputAspectRatio: CGFloat {
        outputAspectRatio(isLandscape: false)
    }
}

enum ShootingOrientationMode: String, CaseIterable, Identifiable, Codable {
    case auto = "auto"
    case portrait = "portrait"
    case landscape = "landscape"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return "自动跟随"
        case .portrait: return "锁定竖屏"
        case .landscape: return "锁定横屏"
        }
    }

    var shortLabel: String {
        switch self {
        case .auto: return "自动"
        case .portrait: return "竖屏"
        case .landscape: return "横屏"
        }
    }
}

enum X2DBodyTheme: String, CaseIterable, Identifiable, Codable {
    case mossGreen = "苔绿机身"
    case obsidian = "曜石黑"

    var id: String { rawValue }
}

// MARK: - 9 Shooting Modes

enum ShootingMode: String, CaseIterable, Identifiable, Codable {
    case normal = "normal"
    case hq = "hq"
    case hqRaw = "hqRaw"
    case up = "up"
    case fast = "fast"
    case nightArt = "nightArt"
    case liveArt = "liveArt"
    case doubleExposure = "doubleExposure"
    case xpanPano = "xpanPano"

    var id: String { rawValue }

    var shortBadge: String {
        switch self {
        case .normal: return "普通"
        case .hq: return "HQ"
        case .hqRaw: return "RAW"
        case .up: return "UP"
        case .fast: return "快速"
        case .nightArt: return "夜景"
        case .liveArt: return "实况"
        case .doubleExposure: return "双曝"
        case .xpanPano: return "全景"
        }
    }

    var displayTitle: String {
        switch self {
        case .normal: return "普通 · LUNA.4I"
        case .hq: return "LUNA 高质量 HQ"
        case .hqRaw: return "LUNA HQ RAW"
        case .up: return "LUNA UP 超高像素"
        case .fast: return "快速拍摄 ISP"
        case .nightArt: return "LUNA 夜景 ART"
        case .liveArt: return "LUNA 动态照片"
        case .doubleExposure: return "双重曝光"
        case .xpanPano: return "XPAN 全景"
        }
    }

    var descriptionText: String {
        switch self {
        case .normal: return "LUNA.4I 日常拍摄，自动平衡高光、降噪与色彩"
        case .hq: return "多帧合成，画质更纯净、细节更扎实"
        case .hqRaw: return "在高质量成片之外，一并保存 DNG 原始数据"
        case .up: return "LUNA Zoom SR 超高像素输出（X2D II 4:3 支持高分放大）"
        case .fast: return "直接调用 ISP，按下即拍、超低延迟"
        case .nightArt: return "长曝光光轨 / 弱光多帧合成，拍夜景更有氛围"
        case .liveArt: return "成片附带约 3 秒动态视频（支持全套相框）"
        case .doubleExposure: return "两次快门叠加同一画面，取景器实时叠影"
        case .xpanPano: return "陀螺仪引导横向扫拍，拼接超宽幅 65:24 全景"
        }
    }
}

// MARK: - AI Color & Aperture Starburst

enum AIColorStyle: String, CaseIterable, Identifiable, Codable {
    case hassleCinema = "hassleCinema"
    case vibrant = "vibrant"
    case realColor = "realColor"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hassleCinema: return "哈苏电影"
        case .vibrant: return "鲜艳"
        case .realColor: return "真实色彩"
        }
    }

    var subtitle: String {
        switch self {
        case .hassleCinema: return "Hassle Cinema"
        case .vibrant: return "Vibrant"
        case .realColor: return "Real Color"
        }
    }

    var linkedPreset: FilmPreset {
        switch self {
        case .hassleCinema: return .hassleCinema
        case .vibrant: return .vibrant
        case .realColor: return .realColor
        }
    }
}

enum ApertureStop: String, CaseIterable, Identifiable, Codable {
    case off = "off"
    case f148 = "f148"
    case f20 = "f20"
    case f28 = "f28"
    case f40 = "f40"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: return "光圈关"
        case .f148: return "f/1.48"
        case .f20: return "f/2.0"
        case .f28: return "f/2.8"
        case .f40: return "f/4.0"
        }
    }

    var shortLabel: String {
        switch self {
        case .off: return "f/AUTO"
        case .f148: return "f/1.48"
        case .f20: return "f/2.0"
        case .f28: return "f/2.8"
        case .f40: return "f/4.0"
        }
    }

    var rays: Int {
        switch self {
        case .off: return 0
        case .f148: return 6
        case .f20: return 6
        case .f28: return 8
        case .f40: return 12
        }
    }

    var starburstIntensity: Double {
        switch self {
        case .off: return 0.0
        case .f148: return 0.55
        case .f20: return 0.72
        case .f28: return 0.88
        case .f40: return 1.0
        }
    }

    func next() -> ApertureStop {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .off }
        return all[(idx + 1) % all.count]
    }
}

// MARK: - 19 Built-in Film Presets + Custom 3D LUT

enum FilmPreset: Identifiable, Equatable, Hashable, Codable {
    case hassleCinema
    case vibrant
    case realColor
    case original
    case natural
    case portrait
    case landscape
    case xpanChrome
    case goldenHour
    case mono
    case fujiFilm
    case leicaM9
    case vivoZeiss
    case vivoFilm
    case portra400
    case ektar100
    case velvia50
    case triX400
    case cinestill800T
    case customLUT(name: String, filename: String)

    var id: String {
        switch self {
        case .hassleCinema: return "hassle_cinema"
        case .vibrant: return "vibrant"
        case .realColor: return "real_color"
        case .original: return "original"
        case .natural: return "natural"
        case .portrait: return "portrait"
        case .landscape: return "landscape"
        case .xpanChrome: return "xpan_chrome"
        case .goldenHour: return "golden_hour"
        case .mono: return "mono"
        case .fujiFilm: return "fuji_film"
        case .leicaM9: return "leica_m9"
        case .vivoZeiss: return "vivo_zeiss"
        case .vivoFilm: return "vivo_film"
        case .portra400: return "portra_400"
        case .ektar100: return "ektar_100"
        case .velvia50: return "velvia_50"
        case .triX400: return "trix_400"
        case .cinestill800T: return "cinestill_800t"
        case .customLUT(_, let filename): return "lut_\(filename)"
        }
    }

    var title: String {
        switch self {
        case .hassleCinema: return "哈苏电影"
        case .vibrant: return "鲜艳"
        case .realColor: return "真实色彩"
        case .original: return "原图"
        case .natural: return "自然"
        case .portrait: return "人像"
        case .landscape: return "风光"
        case .xpanChrome: return "XPAN 正片"
        case .goldenHour: return "黄金时刻"
        case .mono: return "黑白"
        case .fujiFilm: return "富士胶片"
        case .leicaM9: return "徕卡 M9"
        case .vivoZeiss: return "vivo 蔡司"
        case .vivoFilm: return "vivo 胶片"
        case .portra400: return "Portra 400"
        case .ektar100: return "Ektar 100"
        case .velvia50: return "Velvia 50"
        case .triX400: return "Tri-X 400"
        case .cinestill800T: return "CineStill 800T"
        case .customLUT(let name, _): return name
        }
    }

    var shortCode: String {
        switch self {
        case .hassleCinema: return "CINE"
        case .vibrant: return "VIB"
        case .realColor: return "REAL"
        case .original: return "ORIG"
        case .natural: return "HNCS"
        case .portrait: return "PORT"
        case .landscape: return "LAND"
        case .xpanChrome: return "XPAN"
        case .goldenHour: return "GOLD"
        case .mono: return "MONO"
        case .fujiFilm: return "FUJI"
        case .leicaM9: return "M9"
        case .vivoZeiss: return "ZEISS"
        case .vivoFilm: return "VFILM"
        case .portra400: return "P400"
        case .ektar100: return "E100"
        case .velvia50: return "V50"
        case .triX400: return "TX4"
        case .cinestill800T: return "800T"
        case .customLUT: return "LUT"
        }
    }

    /// Internal English key matching Hassle Kam CN convention for metadata & widget deep links.
    var internalKey: String {
        id
    }

    static var builtInPresets: [FilmPreset] {
        [
            .hassleCinema,
            .vibrant,
            .realColor,
            .original,
            .natural,
            .portrait,
            .landscape,
            .xpanChrome,
            .goldenHour,
            .mono,
            .fujiFilm,
            .leicaM9,
            .vivoZeiss,
            .vivoFilm,
            .portra400,
            .ektar100,
            .velvia50,
            .triX400,
            .cinestill800T
        ]
    }

    static func fromKey(_ key: String) -> FilmPreset? {
        builtInPresets.first { $0.id == key }
    }
}

// MARK: - 10 Watermark / Frame Styles (Classic, EXIF Bar, LUNA, 5 Noel Frames)

enum WatermarkStyle: String, CaseIterable, Identifiable, Codable {
    case none = "none"
    case hasselbladClassic = "hasselbladClassic"
    case xpanCinema = "xpanCinema"
    case exifBar = "exifBar"
    case lunaBadge = "lunaBadge"
    case noelBokeh = "noelBokeh"
    case noelSnow = "noelSnow"
    case noelPine = "noelPine"
    case noelNordicRed = "noelNordicRed"
    case noelStarlight = "noelStarlight"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "无相框"
        case .hasselbladClassic: return "哈苏经典白框"
        case .xpanCinema: return "XPAN 电影黑框"
        case .exifBar: return "专业参数条"
        case .lunaBadge: return "LUNA.4I 标志"
        case .noelBokeh: return "圣诞彩晕"
        case .noelSnow: return "冬日落雪"
        case .noelPine: return "松枝红果"
        case .noelNordicRed: return "北欧红韵"
        case .noelStarlight: return "星芒金夜"
        }
    }

    var category: String {
        switch self {
        case .none: return "无"
        case .hasselbladClassic, .xpanCinema: return "经典"
        case .exifBar: return "参数"
        case .lunaBadge: return "LUNA"
        case .noelBokeh, .noelSnow, .noelPine, .noelNordicRed, .noelStarlight: return "圣诞限定"
        }
    }

    var isNoel: Bool {
        category == "圣诞限定"
    }
}

// MARK: - 11 Official App Icons

enum AppIconOption: String, CaseIterable, Identifiable, Codable {
    case defaultIcon = "AppIcon"
    case noelHat = "NoelHat"
    case noelSnow = "NoelSnow"
    case noelPine = "NoelPine"
    case noelLights = "NoelLights"
    case noelNordicRed = "NoelNordicRed"
    case noelSnowflake = "NoelSnowflake"
    case noelScarf = "NoelScarf"
    case noelReindeer = "NoelReindeer"
    case noelFrost = "NoelFrost"
    case noelLaurel = "NoelLaurel"

    var id: String { rawValue }

    /// Value passed to `UIApplication.shared.setAlternateIconName(_:)`. Nil means primary icon.
    var alternateIconName: String? {
        self == .defaultIcon ? nil : rawValue
    }

    var previewAssetName: String {
        "IconPreview_\(rawValue)"
    }

    var title: String {
        switch self {
        case .defaultIcon: return "默认"
        case .noelHat: return "圣诞帽"
        case .noelSnow: return "落雪"
        case .noelPine: return "松枝"
        case .noelLights: return "暖灯"
        case .noelNordicRed: return "北欧红"
        case .noelSnowflake: return "雪花"
        case .noelScarf: return "围巾"
        case .noelReindeer: return "驯鹿"
        case .noelFrost: return "冰霜"
        case .noelLaurel: return "月桂"
        }
    }
}

// MARK: - Grid, Timer, Blend, Manual Controls

enum GridStyle: String, CaseIterable, Identifiable, Codable {
    case none = "关闭"
    case ruleOfThirds = "三分线"
    case goldenRatio = "黄金比例"
    case crosshair = "十字准星"

    var id: String { rawValue }
}

enum SelfTimerOption: Int, CaseIterable, Identifiable, Codable {
    case off = 0
    case sec3 = 3
    case sec5 = 5
    case sec10 = 10

    var id: Int { rawValue }

    var label: String {
        rawValue == 0 ? "关" : "\(rawValue)s"
    }

    func next() -> SelfTimerOption {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .off }
        return all[(idx + 1) % all.count]
    }
}

enum DoubleExposureBlend: String, CaseIterable, Identifiable, Codable {
    case screen = "滤色"
    case softLight = "柔光"
    case multiply = "正片叠底"

    var id: String { rawValue }
}

enum ManualControlType: String, CaseIterable, Identifiable {
    case ev = "EV"
    case iso = "ISO"
    case shutter = "S"
    case whiteBalance = "WB"
    case focus = "MF"

    var id: String { rawValue }
}

// MARK: - Photo Storage Location

enum PhotoStorageLocation: String, CaseIterable, Identifiable, Codable {
    case inApp = "inApp"
    case systemAlbum = "systemAlbum"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .inApp: return "App 内存储"
        case .systemAlbum: return "本机相册"
        }
    }

    var descriptionText: String {
        switch self {
        case .inApp: return "拍摄的照片默认仅保存在 App 内，不主动写入系统相册"
        case .systemAlbum: return "拍摄的照片将直接保存到本机相册，并可在左下角图库中浏览与删除"
        }
    }
}

// MARK: - Photo Metadata & Widget Snapshot

struct CapturedPhotoMeta: Codable, Equatable {
    let bodyMode: CameraBodyMode
    let x2dAspect: X2DAspectRatio
    let shootingMode: ShootingMode
    let focalLengthMM: Int
    let aperture: Double
    let simulatedApertureLabel: String
    let shutterSeconds: Double
    let iso: Int
    let presetName: String
    let presetKey: String
    let isAIHDR: Bool
    let timestamp: Date
    let width: Int
    let height: Int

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

    var resolutionLabel: String {
        let mp = Double(width * height) / 1_000_000.0
        if mp >= 1.0 {
            return String(format: "%.1f MP", mp)
        }
        return "\(width)×\(height)"
    }
}

struct WidgetSnapshot: Codable {
    var bodyMode: CameraBodyMode
    var presetKey: String
    var presetTitle: String
    var presetShortCode: String
    var lastExifLine: String
    var lastAspectLabel: String
    var lastDateString: String
    var hasPhoto: Bool
    var updatedAt: Date

    static let placeholder = WidgetSnapshot(
        bodyMode: .xpan,
        presetKey: FilmPreset.hassleCinema.id,
        presetTitle: FilmPreset.hassleCinema.title,
        presetShortCode: FilmPreset.hassleCinema.shortCode,
        lastExifLine: "24mm  f/1.8  1/125s  ISO 100",
        lastAspectLabel: "65:24",
        lastDateString: "NOEL 8.0",
        hasPhoto: false,
        updatedAt: Date()
    )
}
