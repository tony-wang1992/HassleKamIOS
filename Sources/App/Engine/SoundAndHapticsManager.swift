import Foundation
import AVFoundation
import UIKit

/// Plays bundled mechanical camera WAV sound effects and drives tactile haptics.
final class SoundAndHapticsManager {
    static let shared = SoundAndHapticsManager()

    var soundEnabled: Bool = true
    var hapticsEnabled: Bool = true

    private var players: [String: AVAudioPlayer] = [:]
    private let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let selectionGen = UISelectionFeedbackGenerator()
    private let notificationGen = UINotificationFeedbackGenerator()

    private init() {
        configureAudioSession()
        preloadSounds()
        heavyImpact.prepare()
        mediumImpact.prepare()
        lightImpact.prepare()
        selectionGen.prepare()
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    private func preloadSounds() {
        let names = ["shutter_x2d", "shutter_xpan", "focus_lock", "timer_tick", "boot_x2d"]
        for name in names {
            if let url = Bundle.main.url(forResource: name, withExtension: "wav")
                ?? Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Sounds") {
                if let player = try? AVAudioPlayer(contentsOf: url) {
                    player.prepareToPlay()
                    players[name] = player
                }
            }
        }
    }

    private func play(_ name: String, volume: Float = 0.85) {
        guard soundEnabled, let player = players[name] else { return }
        player.currentTime = 0
        player.volume = volume
        player.play()
    }

    func playShutter(for bodyMode: CameraBodyMode) {
        switch bodyMode {
        case .x2d:
            play("shutter_x2d", volume: 0.92)
            if hapticsEnabled { heavyImpact.impactOccurred(intensity: 0.9) }
        case .xpan:
            play("shutter_xpan", volume: 0.95)
            if hapticsEnabled { mediumImpact.impactOccurred(intensity: 1.0) }
        }
    }

    func playFocusLock() {
        play("focus_lock", volume: 0.45)
        if hapticsEnabled { lightImpact.impactOccurred(intensity: 0.65) }
    }

    func playTimerTick() {
        play("timer_tick", volume: 0.55)
        if hapticsEnabled { lightImpact.impactOccurred(intensity: 0.5) }
    }

    func playBootChime() {
        play("boot_x2d", volume: 0.78)
        if hapticsEnabled {
            mediumImpact.impactOccurred(intensity: 0.8)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
                self?.lightImpact.impactOccurred(intensity: 0.6)
            }
        }
    }

    func tick() {
        if hapticsEnabled { selectionGen.selectionChanged() }
    }

    func notifySuccess() {
        if hapticsEnabled { notificationGen.notificationOccurred(.success) }
    }

    func notifyWarning() {
        if hapticsEnabled { notificationGen.notificationOccurred(.warning) }
    }
}
