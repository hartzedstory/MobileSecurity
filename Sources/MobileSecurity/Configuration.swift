//
//  Configuration.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/27/26.
//

import Foundation

/// The action after a failed integrity check.
public enum ViolationPolicy: Sendable {
    /// Calls ``MobileSecurityConfiguration/onViolation`` and returns. The app
    /// selects the action. This is the default.
    case report

    /// Shows an alert. The alert stops the app.
    case alert

    /// Stops the process immediately.
    ///
    /// - Warning: App Review rejects an app that calls `exit(0)`
    ///   ([Guideline 2.5.1](https://developer.apple.com/app-store/review/guidelines/#software-requirements)).
    ///   An app that stops itself looks the same as a crash. Use ``report`` and
    ///   show your own screen.
    case terminate
}

/// The text and the behavior of the alert.
public struct AlertConfiguration: Sendable {
    /// The title. The default is a localized text.
    public var title: String

    /// The title of the button that closes the alert.
    public var exitActionTitle: String

    /// Replaces the body text. Return `nil` to keep
    /// ``IntegrityViolationType/message``.
    public var messageProvider: (@Sendable (IntegrityViolationType) -> String?)?

    /// `true` stops the app when the user closes the alert. Refer to the
    /// warning on ``ViolationPolicy/terminate``.
    public var terminatesOnDismiss: Bool

    /// - Parameters:
    ///   - title: `nil` gives the localized title of the package.
    ///   - exitActionTitle: `nil` gives the localized button title of the package.
    public init(
        title: String? = nil,
        exitActionTitle: String? = nil,
        messageProvider: (@Sendable (IntegrityViolationType) -> String?)? = nil,
        terminatesOnDismiss: Bool = true
    ) {
        self.title = title ?? LocalizedString.localized("MobileSecurity.alert.title")
        self.exitActionTitle = exitActionTitle ?? LocalizedString.localized("MobileSecurity.alert.exit")
        self.messageProvider = messageProvider
        self.terminatesOnDismiss = terminatesOnDismiss
    }

    public static var `default`: AlertConfiguration { AlertConfiguration() }

    func message(for violation: IntegrityViolationType) -> String {
        messageProvider?(violation) ?? violation.message
    }
}

/// The settings of the package.
///
/// Set them one time, as early as possible at start:
///
/// ```swift
/// MobileSecurity.configuration.checks = .device
/// MobileSecurity.configuration.violationPolicy = .report
/// MobileSecurity.configuration.onViolation = { violation in
///     window.rootViewController = BlockedViewController(violation: violation)
/// }
/// ```
public struct MobileSecurityConfiguration: Sendable {
    /// The checks that ``PrivacyApplication/validateSecurity()`` runs.
    public var checks: IntegrityCheck = .all

    /// The action after a failed check.
    public var violationPolicy: ViolationPolicy = .report

    /// The text of the alert.
    public var alert: AlertConfiguration = .default

    /// Called on the main thread for each violation, with each policy.
    public var onViolation: (@MainActor @Sendable (IntegrityViolationType) -> Void)?

    public init() {}
}

/// The namespace of the package.
public enum MobileSecurity {

    /// The version of the package.
    public static let version = "1.0.0"

    /// The settings. You can read them and write them from any thread.
    public static var configuration: MobileSecurityConfiguration {
        get { ConfigurationStore.shared.value }
        set { ConfigurationStore.shared.value = newValue }
    }
}

/// Storage with a lock. The settings stay safe on each thread.
final class ConfigurationStore: @unchecked Sendable {
    static let shared = ConfigurationStore()

    private let lock = NSLock()
    private var storage = MobileSecurityConfiguration()

    var value: MobileSecurityConfiguration {
        get {
            lock.lock()
            defer { lock.unlock() }
            return storage
        }
        set {
            lock.lock()
            storage = newValue
            lock.unlock()
        }
    }
}
