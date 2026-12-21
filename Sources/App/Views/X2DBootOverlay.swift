import SwiftUI

/// Metallic light-sweep X2D II boot ceremony played on every cold start
/// and manually replayable by long-pressing the shutter button or from Settings.
struct X2DBootOverlay: View {
    let onFinish: () -> Void

    @State private var sweepProgress: CGFloat = -0.6
    @State private var textOpacity: Double = 0.0
    @State private var lineScale: CGFloat = 0.0
    @State private var didFinish: Bool = false
    @State private var finishWorkItem: DispatchWorkItem? = nil

    private let orange = Color(red: 1.0, green: 0.416, blue: 0.0)

    var body: some View {
        ZStack {
            Color(red: 0.03, green: 0.035, blue: 0.032)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Text("H")
                    .font(.system(size: 72, weight: .bold, design: .serif))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.white.opacity(0.45), .white, .white.opacity(0.35)],
                            startPoint: UnitPoint(x: sweepProgress, y: 0),
                            endPoint: UnitPoint(x: sweepProgress + 0.65, y: 1)
                        )
                    )
                    .shadow(color: .white.opacity(0.15), radius: 18)

                Rectangle()
                    .fill(orange)
                    .frame(width: 44, height: 2.5)
                    .scaleEffect(x: lineScale, y: 1)

                VStack(spacing: 6) {
                    Text("H A S S E L B L A D")
                        .font(.system(size: 17, weight: .semibold))
                        .tracking(5.5)
                        .foregroundColor(.white.opacity(0.92))
                    Text("X 2 D  II  ·  1 0 0 C  M O D E")
                        .font(.caption2.monospacedDigit())
                        .tracking(3.0)
                        .foregroundColor(.white.opacity(0.55))
                }
                .opacity(textOpacity)
            }
        }
        .onAppear {
            didFinish = false
            withAnimation(.easeInOut(duration: 1.25)) {
                sweepProgress = 1.2
            }
            withAnimation(.easeOut(duration: 0.55).delay(0.15)) {
                lineScale = 1.0
                textOpacity = 1.0
            }
            let item = DispatchWorkItem {
                completeOnce()
            }
            finishWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.55, execute: item)
        }
        .onDisappear {
            finishWorkItem?.cancel()
            finishWorkItem = nil
        }
        .onTapGesture {
            completeOnce()
        }
    }

    private func completeOnce() {
        guard !didFinish else { return }
        didFinish = true
        finishWorkItem?.cancel()
        finishWorkItem = nil
        onFinish()
    }
}
