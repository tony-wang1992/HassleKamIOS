import SwiftUI
import UIKit

/// Manages supported interface orientations, programmatic geometry updates (iOS 16+),
/// and current UIWindowScene orientation lookup for seamless portrait/landscape shooting.
final class OrientationManager {
    static let shared = OrientationManager()

    var supportedMask: UIInterfaceOrientationMask = [.portrait, .landscapeLeft, .landscapeRight]

    private init() {}

    func apply(mode: ShootingOrientationMode) {
        let work = { [weak self] in
            guard let self else { return }
            let requestedMask: UIInterfaceOrientationMask?
            switch mode {
            case .auto:
                self.supportedMask = [.portrait, .landscapeLeft, .landscapeRight]
                requestedMask = nil
            case .portrait:
                self.supportedMask = .portrait
                requestedMask = .portrait
            case .landscape:
                self.supportedMask = [.landscapeLeft, .landscapeRight]
                requestedMask = self.currentInterfaceOrientation().isLandscape ? nil : .landscapeRight
            }

            self.notifyViewControllersOfOrientationUpdate()
            if let mask = requestedMask {
                self.requestGeometryUpdate(for: mask)
            }
        }

        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    func requestOrientation(_ target: UIInterfaceOrientationMask) {
        let work = { [weak self] in
            guard let self else { return }
            self.notifyViewControllersOfOrientationUpdate()
            self.requestGeometryUpdate(for: target)
        }

        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    func currentInterfaceOrientation() -> UIInterfaceOrientation {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        let orientation = activeScene?.interfaceOrientation ?? .portrait
        return orientation == .unknown ? .portrait : orientation
    }

    private func notifyViewControllersOfOrientationUpdate() {
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
                window.rootViewController?.presentedViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
        }
    }

    private func requestGeometryUpdate(for mask: UIInterfaceOrientationMask) {
        let preferences = UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: mask)
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            scene.requestGeometryUpdate(preferences) { _ in }
        }
    }
}

/// Application delegate exposing dynamic orientation mask for `OrientationManager`.
final class HassleKamAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        OrientationManager.shared.supportedMask
    }
}

/// Invisible, non-interactive view controller bridge that reports every interface orientation change,
/// including 180-degree landscapeLeft <-> landscapeRight flips and programmatic geometry updates.
struct OrientationObserverView: UIViewControllerRepresentable {
    let onOrientationChange: (UIInterfaceOrientation) -> Void

    func makeUIViewController(context: Context) -> ObserverViewController {
        let vc = ObserverViewController()
        vc.onOrientationChange = onOrientationChange
        return vc
    }

    func updateUIViewController(_ uiViewController: ObserverViewController, context: Context) {
        uiViewController.onOrientationChange = onOrientationChange
    }

    final class ObserverViewController: UIViewController {
        var onOrientationChange: ((UIInterfaceOrientation) -> Void)?
        private var lastReported: UIInterfaceOrientation = .unknown
        private var isGeneratingDeviceNotifications = false

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            if !isGeneratingDeviceNotifications {
                UIDevice.current.beginGeneratingDeviceOrientationNotifications()
                isGeneratingDeviceNotifications = true
            }
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleDeviceOrientationChanged),
                name: UIDevice.orientationDidChangeNotification,
                object: nil
            )
            reportCurrentOrientationIfNeeded()
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            NotificationCenter.default.removeObserver(
                self,
                name: UIDevice.orientationDidChangeNotification,
                object: nil
            )
            if isGeneratingDeviceNotifications {
                UIDevice.current.endGeneratingDeviceOrientationNotifications()
                isGeneratingDeviceNotifications = false
            }
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            reportCurrentOrientationIfNeeded()
        }

        override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
            super.viewWillTransition(to: size, with: coordinator)
            coordinator.animate(alongsideTransition: nil) { [weak self] _ in
                self?.reportCurrentOrientationIfNeeded()
            }
        }

        @objc private func handleDeviceOrientationChanged() {
            reportCurrentOrientationIfNeeded()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                self?.reportCurrentOrientationIfNeeded()
            }
        }

        private func reportCurrentOrientationIfNeeded() {
            let sceneOrientation = view.window?.windowScene?.interfaceOrientation
                ?? OrientationManager.shared.currentInterfaceOrientation()
            guard sceneOrientation != .unknown, sceneOrientation != lastReported else { return }
            lastReported = sceneOrientation
            DispatchQueue.main.async { [weak self] in
                self?.onOrientationChange?(sceneOrientation)
            }
        }
    }
}
