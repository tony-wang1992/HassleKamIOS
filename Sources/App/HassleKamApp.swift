import SwiftUI

@main
struct HassleKamApp: App {
    @StateObject private var engine = CameraEngine()
    @State private var showSplash: Bool = true
    @State private var showX2DBoot: Bool = false

    init() {
        UIApplication.shared.isIdleTimerDisabled = true
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                CameraView(engine: engine, triggerX2DBoot: {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        showX2DBoot = true
                    }
                    SoundAndHapticsManager.shared.playBootChime()
                })

                if showX2DBoot {
                    X2DBootOverlay {
                        withAnimation(.easeOut(duration: 0.35)) {
                            showX2DBoot = false
                        }
                    }
                    .transition(.opacity)
                    .zIndex(20)
                }

                if showSplash && engine.showNoelSplashOnLaunch {
                    NoelSplashView(engine: engine) {
                        withAnimation(.easeInOut(duration: 0.38)) {
                            showSplash = false
                        }
                    }
                    .transition(.opacity)
                    .zIndex(30)
                }
            }
            .preferredColorScheme(.dark)
            .onOpenURL { url in
                showSplash = false
                engine.handleDeepLink(url)
            }
            .onAppear {
                if !engine.showNoelSplashOnLaunch {
                    showSplash = false
                }
            }
        }
    }
}
