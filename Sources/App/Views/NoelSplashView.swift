import SwiftUI

/// Festive Noel 8.0 interactive snowfall splash screen with first-run 11-icon picker
/// and clean "继续" CTA (zero group QR / promotion nags).
struct NoelSplashView: View {
    @ObservedObject var engine: CameraEngine
    let onContinue: () -> Void

    @State private var flakes: [SnowFlake] = (0..<58).map { _ in SnowFlake.random() }
    @State private var touchPoint: CGPoint? = nil
    @State private var appeared: Bool = false

    private let gold = Color(red: 0.96, green: 0.81, blue: 0.55)
    private let orange = Color(red: 1.0, green: 0.416, blue: 0.0)
    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.2"
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height

            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.04, green: 0.06, blue: 0.07),
                        Color(red: 0.07, green: 0.11, blue: 0.10),
                        Color(red: 0.03, green: 0.03, blue: 0.04)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                // Interactive snowfall canvas
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    Canvas { context, size in
                        let t = timeline.date.timeIntervalSinceReferenceDate
                        for flake in flakes {
                            let baseX = (flake.x * size.width + sin(t * flake.swaySpeed + flake.phase) * 18)
                                .truncatingRemainder(dividingBy: max(1, size.width))
                            let baseY = ((flake.y + t * flake.fallSpeed).truncatingRemainder(dividingBy: 1.0)) * size.height

                            var fx = baseX < 0 ? baseX + size.width : baseX
                            var fy = baseY

                            // Gentle interactive push away from finger
                            if let tp = touchPoint {
                                let dx = fx - tp.x
                                let dy = fy - tp.y
                                let dist = max(1, sqrt(dx * dx + dy * dy))
                                if dist < 110 {
                                    let push = (110 - dist) * 0.45
                                    fx += (dx / dist) * push
                                    fy += (dy / dist) * push
                                }
                            }

                            let rect = CGRect(x: fx, y: fy, width: flake.radius * 2, height: flake.radius * 2)
                            context.opacity = flake.alpha
                            context.fill(
                                Path(ellipseIn: rect),
                                with: .color(flake.isGold ? gold : .white)
                            )
                        }
                    }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)

                if isLandscape {
                    HStack(spacing: 24) {
                        brandShowcase(iconSize: 78, titleSize: 30, spacing: 14)
                            .frame(maxWidth: .infinity)

                        VStack(spacing: 14) {
                            iconPickerCard(horizontalPadding: 14, iconSize: 48)
                            continueButton(horizontalPadding: 0, bottomPadding: 0)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 20)
                } else {
                    VStack(spacing: 22) {
                        Spacer()

                        brandShowcase(iconSize: 96, titleSize: 36, spacing: 22)

                        Spacer()

                        iconPickerCard(horizontalPadding: 20, iconSize: 54)
                            .padding(.horizontal, 16)

                        continueButton(horizontalPadding: 28, bottomPadding: 28)
                    }
                }
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in touchPoint = value.location }
                .onEnded { _ in touchPoint = nil }
        )
        .onAppear {
            withAnimation(.spring(response: 0.65, dampingFraction: 0.78)) {
                appeared = true
            }
        }
    }

    private func brandShowcase(iconSize: CGFloat, titleSize: CGFloat, spacing: CGFloat) -> some View {
        VStack(spacing: spacing) {
            // Active app icon showcase
            Image(engine.activeIcon.previewAssetName)
                .resizable()
                .scaledToFit()
                .frame(width: iconSize, height: iconSize)
                .shadow(color: gold.opacity(0.28), radius: 24, y: 8)
                .scaleEffect(appeared ? 1.0 : 0.85)
                .opacity(appeared ? 1.0 : 0.0)

            VStack(spacing: 8) {
                Text("✦  NOEL EDITION · v\(appVersion)  ✦")
                    .font(.caption2.weight(.semibold))
                    .tracking(2.4)
                    .foregroundColor(gold)

                Text("Hassle Kam.")
                    .font(.system(size: titleSize, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                Text("XPAN 65:24 · X2D II · LUNA.4I AI HDR · 3D LUT")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.65))
                    .multilineTextAlignment(.center)

                Text("Yume. System 原作授权风格 · iOS 原生重构")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.42))
            }
            .opacity(appeared ? 1.0 : 0.0)
            .offset(y: appeared ? 0 : 12)
        }
    }

    private func iconPickerCard(horizontalPadding: CGFloat, iconSize: CGFloat) -> some View {
        // First-run 11-icon quick picker
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("选择你的圣诞限定图标（11 款）")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.white.opacity(0.88))
                    Spacer()
                    Text("当前：\(engine.activeIcon.title)")
                        .font(.caption2)
                        .foregroundColor(gold)
                }
                Text("首次安装可挑选专属图标，后续可随时在「相机设置」中更改")
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.5))
            }
            .padding(.horizontal, horizontalPadding)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(AppIconOption.allCases) { option in
                        let isSelected = engine.activeIcon == option
                        Button {
                            engine.setAppIcon(option)
                        } label: {
                            VStack(spacing: 5) {
                                Image(option.previewAssetName)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: iconSize, height: iconSize)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(isSelected ? orange : Color.white.opacity(0.14), lineWidth: isSelected ? 2.2 : 0.8)
                                    )
                                Text(option.title)
                                    .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                                    .foregroundColor(isSelected ? gold : .white.opacity(0.75))
                            }
                        }
                    }
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, 4)
            }
        }
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func continueButton(horizontalPadding: CGFloat, bottomPadding: CGFloat) -> some View {
        Button {
            SoundAndHapticsManager.shared.tick()
            onContinue()
        } label: {
            HStack(spacing: 8) {
                Text("继续")
                    .font(.headline.weight(.semibold))
                Image(systemName: "arrow.right")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundColor(.black)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                LinearGradient(colors: [gold, orange], startPoint: .leading, endPoint: .trailing),
                in: Capsule()
            )
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.bottom, bottomPadding)
    }
}

private struct SnowFlake {
    let x: Double
    let y: Double
    let radius: Double
    let fallSpeed: Double
    let swaySpeed: Double
    let phase: Double
    let alpha: Double
    let isGold: Bool

    static func random() -> SnowFlake {
        SnowFlake(
            x: Double.random(in: 0...1),
            y: Double.random(in: 0...1),
            radius: Double.random(in: 1.0...2.9),
            fallSpeed: Double.random(in: 0.03...0.085),
            swaySpeed: Double.random(in: 0.5...1.6),
            phase: Double.random(in: 0...(2 * .pi)),
            alpha: Double.random(in: 0.25...0.78),
            isGold: Double.random(in: 0...1) < 0.22
        )
    }
}
