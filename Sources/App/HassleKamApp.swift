import SwiftUI

@main
struct HassleKamApp: App {
    @UIApplicationDelegateAdaptor(HassleKamAppDelegate.self) private var appDelegate
    @StateObject private var engine = CameraEngine()
    @State private var showX2DBoot: Bool = true
    @State private var bootPlaybackID: UUID = UUID()
    @State private var hasTriggeredColdBoot: Bool = false

    init() {
        UIApplication.shared.isIdleTimerDisabled = true
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                CameraView(
                    engine: engine,
                    isOnboardingActive: !engine.hasCompletedInitialIconSetup,
                    triggerX2DBoot: {
                        bootPlaybackID = UUID()
                        withAnimation(.easeInOut(duration: 0.25)) {
                            showX2DBoot = true
                        }
                        SoundAndHapticsManager.shared.playBootChime()
                    }
                )

                if !engine.hasCompletedInitialIconSetup {
                    NoelSplashView(engine: engine) {
                        withAnimation(.easeInOut(duration: 0.38)) {
                            engine.completeInitialIconSetup()
                        }
                    }
                    .transition(.opacity)
                    .zIndex(30)
                }

                if showX2DBoot {
                    X2DBootOverlay {
                        withAnimation(.easeOut(duration: 0.35)) {
                            showX2DBoot = false
                        }
                    }
                    .id(bootPlaybackID)
                    .transition(.opacity)
                    .zIndex(40)
                }
            }
            .preferredColorScheme(.dark)
            .onOpenURL { url in
                engine.handleDeepLink(url)
            }
            .onAppear {
                if !hasTriggeredColdBoot {
                    hasTriggeredColdBoot = true
                    SoundAndHapticsManager.shared.playBootChime()
                }
            }
        }
    }
}
