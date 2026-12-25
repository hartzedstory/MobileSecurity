//
//  PrivacyApplication.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/26/26.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

/// The device integrity checks for the application.
///
/// ```swift
/// func application(_ app: UIApplication, didFinishLaunchingWithOptions _: LaunchOptions?) -> Bool {
///     MobileSecurity.configuration.checks = .device
///     guard PrivacyApplication.validateSecurity().isSecure else { return true }
///     // …continue normal launch
///     return true
/// }
/// ```
public enum PrivacyApplication {

    private static let integrity = Integrity()

    /// Runs the configured checks and applies
    /// ``MobileSecurityConfiguration/violationPolicy``.
    ///
    /// The method stops at the first fault. Call ``audit(checks:)`` to get all
    /// the faults.
    ///
    /// - Parameter checks: Replaces the configured checks for this call only.
    /// - Returns: The result of the checks.
    @discardableResult
    public static func validateSecurity(checks: IntegrityCheck? = nil) -> IntegrityViolation {
        let configuration = MobileSecurity.configuration
        let result = integrity.evaluate(checks: checks ?? configuration.checks)

        if let violation = result.violationType {
            handle(violation, configuration: configuration)
        }
        return result
    }

    /// Runs all the configured checks and reports all the faults. The method
    /// applies no policy. It shows nothing and it stops nothing.
    public static func audit(checks: IntegrityCheck? = nil) -> IntegrityReport {
        integrity.audit(checks: checks ?? MobileSecurity.configuration.checks)
    }

    /// `true` if the app operates in the iOS Simulator.
    public static var isSimulator: Bool {
        integrity.isSimulator()
    }

    // MARK: - Policy

    private static func handle(_ violation: IntegrityViolationType, configuration: MobileSecurityConfiguration) {
        MainActorBridge.enqueue {
            configuration.onViolation?(violation)

            switch configuration.violationPolicy {
            case .report:
                break
            case .alert:
                presentAlert(for: violation, configuration: configuration)
            case .terminate:
                terminate()
            }
        }
    }

    @MainActor
    private static func presentAlert(for violation: IntegrityViolationType, configuration: MobileSecurityConfiguration) {
        guard let presenter = UIViewController.topMost else { return }
        guard !(presenter.presentedViewController is UIAlertController) else { return }

        let alertConfiguration = configuration.alert
        let alert = UIAlertController(
            title: alertConfiguration.title,
            message: alertConfiguration.message(for: violation),
            preferredStyle: .alert
        )
        alert.addAction(
            UIAlertAction(title: alertConfiguration.exitActionTitle, style: .destructive) { _ in
                if alertConfiguration.terminatesOnDismiss {
                    terminate()
                }
            }
        )
        presenter.present(alert, animated: true)
    }

    /// Stops the process.
    ///
    /// The app goes to the background first. Thus the app switcher does not
    /// keep the last frame.
    ///
    /// - Warning: Refer to the warning on ``ViolationPolicy/terminate``.
    @MainActor
    private static func terminate() {
        UIControl().sendAction(#selector(URLSessionTask.suspend), to: UIApplication.shared, for: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            exit(0)
        }
    }
}

#endif
