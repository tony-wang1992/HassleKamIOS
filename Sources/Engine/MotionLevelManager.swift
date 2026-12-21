import Foundation
import CoreMotion
import Combine

/// 60Hz smoothed roll & pitch level indicator powered by CoreMotion.
final class MotionLevelManager: ObservableObject {
    @Published var rollDegrees: Double = 0.0
    @Published var isLevel: Bool = true

    private let motionManager = CMMotionManager()
    private var smoothedRoll: Double = 0.0
    private let alpha: Double = 0.18

    func start() {
        guard motionManager.isDeviceMotionAvailable else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 60.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let gravity = motion?.gravity else { return }
            let rawRadians = atan2(gravity.x, -gravity.y)
            let rawDegrees = rawRadians * 180.0 / .pi
            self.smoothedRoll = self.smoothedRoll * (1.0 - self.alpha) + rawDegrees * self.alpha
            self.rollDegrees = self.smoothedRoll
            self.isLevel = abs(self.smoothedRoll) < 0.8
        }
    }

    func stop() {
        motionManager.stopDeviceMotionUpdates()
    }
}
