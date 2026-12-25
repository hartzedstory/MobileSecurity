//
//  PrivacyScreen.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/26/26.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

/// Hides app content from screenshots, screen recordings and the app switcher.
///
/// Protect a whole app from its scene delegate:
///
/// ```swift
/// func scene(_ scene: UIScene, willConnectTo _: UISceneSession, options _: ConnectionOptions) {
///     guard let window else { return }
///     PrivacyScreen.enableSecurity(at: window, configuration: .warning())
/// }
/// ```
///
/// Or one screen at a time:
///
/// ```swift
/// override func viewDidAppear(_ animated: Bool) {
///     super.viewDidAppear(animated)
///     PrivacyScreen.enableSecurity(at: self)
/// }
///
/// override func viewWillDisappear(_ animated: Bool) {
///     super.viewWillDisappear(animated)
///     PrivacyScreen.disableSecurity(at: self)
/// }
/// ```
///
/// Each target keeps its own protection. Thus you can protect a window and a
/// view in that window at the same time. Remove each protection through its own
/// target. ``disableSecurity()`` removes all of them.
///
/// - Note: Call each method from the main thread.
@MainActor
public enum PrivacyScreen {

    /// One controller for each target. The key is weak.
    private static let controllers = NSMapTable<UIView, PrivacyScreenController>.weakToStrongObjects()

    // MARK: - Enable

    /// Protects a window and all the content above it.
    public static func enableSecurity(
        at window: UIWindow,
        configuration: PrivacyScreenConfiguration = .default
    ) {
        enable(.container(window), key: window, host: window, configuration: configuration)
    }

    /// Protects one view. The view keeps its position.
    public static func enableSecurity(
        at view: UIView,
        configuration: PrivacyScreenConfiguration = .default
    ) {
        enable(.wrapped(view), key: view, host: view.window ?? view, configuration: configuration)
    }

    /// Protects the root view of a view controller and its content.
    public static func enableSecurity(
        at viewController: UIViewController,
        configuration: PrivacyScreenConfiguration = .default
    ) {
        viewController.loadViewIfNeeded()
        guard let root = viewController.viewIfLoaded else { return }
        enable(.container(root), key: root, host: root.window ?? root, configuration: configuration)
    }

    // MARK: - Disable

    /// Removes the protection of `view`.
    public static func disableSecurity(at view: UIView) {
        guard let controller = controllers.object(forKey: view) else { return }
        controller.disable()
        controllers.removeObject(forKey: view)
    }

    /// Removes the protection of the root view of a view controller.
    public static func disableSecurity(at viewController: UIViewController) {
        guard let root = viewController.viewIfLoaded else { return }
        disableSecurity(at: root)
    }

    /// Removes all the protections.
    public static func disableSecurity() {
        for controller in activeControllers {
            controller.disable()
        }
        controllers.removeAllObjects()
    }

    // MARK: - State

    /// `true` if `view` is protected.
    public static func isEnabled(at view: UIView) -> Bool {
        controllers.object(forKey: view)?.isEnabled ?? false
    }

    /// `true` if the root view of a view controller is protected.
    public static func isEnabled(at viewController: UIViewController) -> Bool {
        guard let root = viewController.viewIfLoaded else { return false }
        return isEnabled(at: root)
    }

    /// `true` if one protection or more are installed.
    public static var isEnabled: Bool {
        activeControllers.contains { $0.isEnabled }
    }

    /// The number of protected targets.
    public static var protectedTargetCount: Int {
        activeControllers.count
    }

    /// `true` during a screen recording, a mirror or a capture.
    public static var isBeingCaptured: Bool {
        UIScreen.main.isCaptured
    }

    // MARK: - Registry

    private static var activeControllers: [PrivacyScreenController] {
        controllers.objectEnumerator()?.allObjects as? [PrivacyScreenController] ?? []
    }

    private static func enable(
        _ target: PrivacyScreenController.Target,
        key: UIView,
        host: UIView,
        configuration: PrivacyScreenConfiguration
    ) {
        if let existing = controllers.object(forKey: key) {
            // Already protected. Do not install a second field.
            guard !existing.isEnabled else { return }
            controllers.removeObject(forKey: key)
        }

        let controller = PrivacyScreenController()
        controller.enable(on: target, host: host, configuration: configuration)
        controllers.setObject(controller, forKey: key)
    }
}

// MARK: - Controller

/// Controls the protection of one target.
@MainActor
final class PrivacyScreenController {

    enum Target {
        case container(UIView)
        case wrapped(UIView)
    }

    private let secureField = SecurityTextField()
    private let observers = ObserverTokens()
    private var configuration: PrivacyScreenConfiguration = .default
    private var captureOverlay: CaptureOverlayView?
    private weak var overlayHost: UIView?

    var isEnabled: Bool { secureField.isAttached || !observers.isEmpty }

    // MARK: - Enable

    func enable(on target: Target, host: UIView, configuration: PrivacyScreenConfiguration) {
        guard !isEnabled else { return }

        self.configuration = configuration
        self.overlayHost = host

        if configuration.blocksScreenCapture {
            switch target {
            case .container(let container):
                secureField.attach(coveringChildrenOf: container)
            case .wrapped(let view):
                secureField.attach(wrapping: view)
            }
        }

        startObserving()
        // A capture can be in operation already. Show the state now.
        updateCaptureOverlay(isCaptured: UIScreen.main.isCaptured, notify: false)
    }

    // MARK: - Disable

    func disable() {
        observers.removeAll()
        removeCaptureOverlay()
        secureField.detach()
        overlayHost = nil
        configuration = .default
    }

    // MARK: - Observation

    private func startObserving() {
        let center = NotificationCenter.default

        // Use the notification. KVO on `UIScreen.isCaptured` is not reliable.
        observers.append(
            center.addObserver(
                forName: UIScreen.capturedDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let self else { return }
                let isCaptured = (notification.object as? UIScreen ?? UIScreen.main).isCaptured
                MainActorBridge.enqueue {
                    self.updateCaptureOverlay(isCaptured: isCaptured, notify: true)
                }
            }
        )

        observers.append(
            center.addObserver(
                forName: UIApplication.userDidTakeScreenshotNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                guard let self else { return }
                MainActorBridge.enqueue {
                    self.configuration.onScreenshot?()
                }
            }
        )
    }

    // MARK: - Overlay

    private func updateCaptureOverlay(isCaptured: Bool, notify: Bool) {
        if notify {
            configuration.onCaptureStateChange?(isCaptured)
        }
        guard let overlay = configuration.captureOverlay else { return }

        if isCaptured {
            showCaptureOverlay(overlay)
        } else {
            removeCaptureOverlay()
        }
    }

    private func showCaptureOverlay(_ overlay: PrivacyScreenConfiguration.CaptureOverlay) {
        guard captureOverlay == nil else { return }
        // Use the key window. The cover must stay above all the content.
        guard let host = UIApplication.activeKeyWindow ?? overlayHost else { return }

        let view = CaptureOverlayView(
            message: overlay.message,
            image: overlay.image,
            blurStyle: overlay.blurStyle
        )
        view.pin(to: host)
        captureOverlay = view
    }

    private func removeCaptureOverlay() {
        captureOverlay?.removeFromSuperview()
        captureOverlay = nil
    }
}

// MARK: - Observer tokens

/// Keeps the notification tokens and removes them at release.
///
/// A controller is released without a call to `disable()` when its target view
/// is released. The tokens must go with it.
final class ObserverTokens: @unchecked Sendable {

    private let lock = NSLock()
    private var tokens: [NSObjectProtocol] = []

    var isEmpty: Bool {
        lock.lock()
        defer { lock.unlock() }
        return tokens.isEmpty
    }

    func append(_ token: NSObjectProtocol) {
        lock.lock()
        tokens.append(token)
        lock.unlock()
    }

    func removeAll() {
        lock.lock()
        let current = tokens
        tokens = []
        lock.unlock()
        current.forEach(NotificationCenter.default.removeObserver)
    }

    deinit {
        removeAll()
    }
}

#endif
