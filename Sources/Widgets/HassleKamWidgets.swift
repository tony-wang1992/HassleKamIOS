import WidgetKit
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Timeline Provider

struct HassleKamTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let thumbnail: UIImage?
}

struct HassleKamWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> HassleKamTimelineEntry {
        HassleKamTimelineEntry(date: Date(), snapshot: .placeholder, thumbnail: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (HassleKamTimelineEntry) -> Void) {
        let entry = HassleKamTimelineEntry(
            date: Date(),
            snapshot: SharedStore.shared.loadSnapshot(),
            thumbnail: SharedStore.shared.loadLastCaptureImage()
        )
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HassleKamTimelineEntry>) -> Void) {
        let entry = HassleKamTimelineEntry(
            date: Date(),
            snapshot: SharedStore.shared.loadSnapshot(),
            thumbnail: SharedStore.shared.loadLastCaptureImage()
        )
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

// MARK: - iOS 16 / 17+ Widget Background Compatibility

private extension View {
    @ViewBuilder
    func hkWidgetBackground(_ color: Color) -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(color, for: .widget)
        } else {
            self.background(color)
        }
    }
}

private let hkOrange = Color(red: 1.0, green: 0.416, blue: 0.0)
private let hkGold = Color(red: 0.96, green: 0.81, blue: 0.55)

// MARK: - 1 & 2. XPAN Film Strip Widget (Dark & Light)

struct XPANFilmStripView: View {
    let entry: HassleKamTimelineEntry
    let isDark: Bool

    private var bgColor: Color { isDark ? Color(red: 0.055, green: 0.055, blue: 0.06) : Color(red: 0.965, green: 0.955, blue: 0.935) }
    private var primary: Color { isDark ? .white : Color(red: 0.10, green: 0.10, blue: 0.11) }
    private var secondary: Color { isDark ? Color.white.opacity(0.55) : Color.black.opacity(0.48) }
    private var holeColor: Color { isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10) }

    var body: some View {
        Link(destination: URL(string: "hasslekam://launch?body=xpan&mode=normal")!) {
            VStack(spacing: 6) {
                // Top film sprocket holes
                sprocketRow

                // 65:24 wide photo strip
                ZStack {
                    if let uiImage = entry.thumbnail {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                    } else {
                        LinearGradient(
                            colors: isDark
                                ? [Color(red: 0.10, green: 0.14, blue: 0.12), Color(red: 0.05, green: 0.05, blue: 0.06)]
                                : [Color(red: 0.87, green: 0.85, blue: 0.81), Color(red: 0.93, green: 0.92, blue: 0.89)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        HStack(spacing: 8) {
                            Image(systemName: "camera.aperture")
                                .font(.title2)
                                .foregroundColor(hkOrange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("XPAN 65:24")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(primary)
                                Text("轻点打开取景器 · 拍摄第一帧")
                                    .font(.system(size: 10))
                                    .foregroundColor(secondary)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(hkOrange.opacity(0.25), lineWidth: 0.6)
                )

                // Telemetry footer
                HStack(spacing: 6) {
                    Text("XPAN \(entry.snapshot.lastAspectLabel)")
                        .font(.system(size: 9, weight: .bold).monospacedDigit())
                        .foregroundColor(hkOrange)
                    Text(entry.snapshot.lastExifLine)
                        .font(.system(size: 8.5).monospacedDigit())
                        .foregroundColor(primary.opacity(0.85))
                        .lineLimit(1)
                    Spacer()
                    Text(entry.snapshot.presetTitle)
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundColor(secondary)
                        .lineLimit(1)
                }

                // Bottom film sprocket holes
                sprocketRow
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .hkWidgetBackground(bgColor)
        }
    }

    private var sprocketRow: some View {
        HStack(spacing: 0) {
            ForEach(0..<12, id: \.self) { idx in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(holeColor)
                    .frame(width: 11, height: 5.5)
                if idx < 11 { Spacer(minLength: 2) }
            }
        }
    }
}

struct XPANFilmStripDarkWidget: Widget {
    let kind = "XPANFilmStripDarkWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HassleKamWidgetProvider()) { entry in
            XPANFilmStripView(entry: entry, isDark: true)
        }
        .configurationDisplayName("XPAN 胶片条 · 深色")
        .description("展示最近一张 65:24 宽幅照片与拍摄参数（深色胶片风格）。")
        .supportedFamilies([.systemMedium])
    }
}

struct XPANFilmStripLightWidget: Widget {
    let kind = "XPANFilmStripLightWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HassleKamWidgetProvider()) { entry in
            XPANFilmStripView(entry: entry, isDark: false)
        }
        .configurationDisplayName("XPAN 胶片条 · 浅色")
        .description("展示最近一张 65:24 宽幅照片与拍摄参数（浅色画廊风格）。")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: - 3 & 4. Quick Bar Widget (Dark & Light)

struct QuickBarWidgetView: View {
    let entry: HassleKamTimelineEntry
    let isDark: Bool

    private var bgColor: Color { isDark ? Color(red: 0.06, green: 0.065, blue: 0.06) : Color(red: 0.96, green: 0.955, blue: 0.94) }
    private var tileBg: Color { isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.055) }
    private var primary: Color { isDark ? .white : Color(red: 0.11, green: 0.11, blue: 0.12) }
    private var secondary: Color { isDark ? Color.white.opacity(0.55) : Color.black.opacity(0.45) }

    private let items: [(title: String, sub: String, icon: String, url: String)] = [
        ("XPAN", "65:24", "rectangle.split.1x2.fill", "hasslekam://launch?body=xpan&mode=normal"),
        ("X2D II", "4:3", "camera.fill", "hasslekam://launch?body=x2d&mode=normal"),
        ("PANO", "全景", "pano.fill", "hasslekam://launch?body=xpan&mode=xpanPano"),
        ("NIGHT", "夜景", "moon.stars.fill", "hasslekam://launch?body=x2d&mode=nightArt"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 4) {
                    Text("H")
                        .font(.system(size: 13, weight: .bold, design: .serif))
                        .foregroundColor(hkOrange)
                    Text("HASSLE KAM · 快捷栏")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.0)
                        .foregroundColor(primary)
                }
                Spacer()
                Text(entry.snapshot.presetShortCode)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(isDark ? hkGold : hkOrange)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(tileBg, in: Capsule())
            }

            HStack(spacing: 8) {
                ForEach(items, id: \.title) { item in
                    Link(destination: URL(string: item.url)!) {
                        VStack(spacing: 6) {
                            Image(systemName: item.icon)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(item.title == "XPAN" ? hkOrange : primary)
                            VStack(spacing: 1) {
                                Text(item.title)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(primary)
                                Text(item.sub)
                                    .font(.system(size: 8.5))
                                    .foregroundColor(secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(tileBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06), lineWidth: 0.7)
                        )
                    }
                }
            }
        }
        .padding(12)
        .hkWidgetBackground(bgColor)
    }
}

struct QuickBarDarkWidget: Widget {
    let kind = "QuickBarDarkWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HassleKamWidgetProvider()) { entry in
            QuickBarWidgetView(entry: entry, isDark: true)
        }
        .configurationDisplayName("快捷栏 · 深色")
        .description("一键直达 XPAN / X2D II / PANO / NIGHT 拍摄模式（深色）。")
        .supportedFamilies([.systemMedium])
    }
}

struct QuickBarLightWidget: Widget {
    let kind = "QuickBarLightWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HassleKamWidgetProvider()) { entry in
            QuickBarWidgetView(entry: entry, isDark: false)
        }
        .configurationDisplayName("快捷栏 · 浅色")
        .description("一键直达 XPAN / X2D II / PANO / NIGHT 拍摄模式（浅色）。")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: - 5 & 6. Shutter Dial Widget (Dark & Light)

struct ShutterDialWidgetView: View {
    let entry: HassleKamTimelineEntry
    let isDark: Bool
    @Environment(\.widgetFamily) private var family

    private var bgColor: Color { isDark ? Color(red: 0.055, green: 0.058, blue: 0.06) : Color(red: 0.96, green: 0.955, blue: 0.935) }
    private var primary: Color { isDark ? .white : Color(red: 0.11, green: 0.11, blue: 0.12) }
    private var secondary: Color { isDark ? Color.white.opacity(0.58) : Color.black.opacity(0.48) }
    private var dialRing: Color { isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.14) }
    private var pillBg: Color { isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06) }

    private let quickPresets: [(label: String, key: String)] = [
        ("哈苏电影", "hassle_cinema"),
        ("vivo 蔡司", "vivo_zeiss"),
        ("Portra 400", "portra_400"),
        ("黑白", "mono"),
    ]

    var body: some View {
        HStack(spacing: 14) {
            // Tactile mechanical shutter dial graphic
            Link(destination: URL(string: "hasslekam://launch?preset=\(entry.snapshot.presetKey)")!) {
                ZStack {
                    Circle()
                        .fill(isDark ? Color(red: 0.11, green: 0.115, blue: 0.12) : Color.white)
                        .shadow(color: .black.opacity(isDark ? 0.4 : 0.12), radius: 4, y: 2)
                    Circle()
                        .strokeBorder(dialRing, style: StrokeStyle(lineWidth: 2, dash: [2, 3.5]))
                        .padding(5)
                    // Orange index marker
                    Capsule()
                        .fill(hkOrange)
                        .frame(width: 3.5, height: 10)
                        .offset(y: -36)
                    VStack(spacing: 2) {
                        Text(entry.snapshot.presetShortCode)
                            .font(.system(size: 16, weight: .bold).monospacedDigit())
                            .foregroundColor(hkOrange)
                        Text(entry.snapshot.presetTitle)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(primary)
                            .lineLimit(1)
                        Text(entry.snapshot.bodyMode.rawValue)
                            .font(.system(size: 7.5, weight: .semibold))
                            .foregroundColor(secondary)
                    }
                    .padding(.horizontal, 6)
                }
                .frame(width: family == .systemSmall ? 116 : 104, height: family == .systemSmall ? 116 : 104)
            }

            if family != .systemSmall {
                VStack(alignment: .leading, spacing: 6) {
                    Text("快门拨盘 · 色彩直达")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(primary)
                    Text("点击快速以指定胶片色彩启动相机")
                        .font(.system(size: 8.5))
                        .foregroundColor(secondary)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                        ForEach(quickPresets, id: \.key) { preset in
                            let active = entry.snapshot.presetKey == preset.key
                            Link(destination: URL(string: "hasslekam://launch?preset=\(preset.key)")!) {
                                Text(preset.label)
                                    .font(.system(size: 9.5, weight: active ? .bold : .medium))
                                    .foregroundColor(active ? .black : primary)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(active ? hkOrange : pillBg, in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .hkWidgetBackground(bgColor)
    }
}

struct ShutterDialDarkWidget: Widget {
    let kind = "ShutterDialDarkWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HassleKamWidgetProvider()) { entry in
            ShutterDialWidgetView(entry: entry, isDark: true)
        }
        .configurationDisplayName("快门拨盘 · 深色")
        .description("机械快门拨盘样式，快速切换当前胶片色彩风格（深色）。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct ShutterDialLightWidget: Widget {
    let kind = "ShutterDialLightWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HassleKamWidgetProvider()) { entry in
            ShutterDialWidgetView(entry: entry, isDark: false)
        }
        .configurationDisplayName("快门拨盘 · 浅色")
        .description("机械快门拨盘样式，快速切换当前胶片色彩风格（浅色）。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Widget Bundle (6 Total)

@main
struct HassleKamWidgetBundle: WidgetBundle {
    var body: some Widget {
        XPANFilmStripDarkWidget()
        XPANFilmStripLightWidget()
        QuickBarDarkWidget()
        QuickBarLightWidget()
        ShutterDialDarkWidget()
        ShutterDialLightWidget()
    }
}
