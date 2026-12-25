//
//  PrivacyConfig.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/26/26.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

/// One privacy screen setting.
///
/// - Note: Use ``PrivacyScreenConfiguration`` in place of this type.
@available(*, deprecated, message: "Use PrivacyScreenConfiguration instead.")
public enum PrivacyConfigType {
    case recordingWarningMessage(String)
    case recordingWarningImage(UIImage)
    case none
}

/// The global privacy screen settings.
///
/// - Note: Send a ``PrivacyScreenConfiguration`` to
///   `PrivacyScreen.enableSecurity(at:configuration:)` in place of this type.
@available(*, deprecated, message: "Pass a PrivacyScreenConfiguration to PrivacyScreen.enableSecurity(at:configuration:) instead.")
public enum PrivacyConfig {

    private static let store = PrivacyConfigStore()

    public static func config(_ configurationSet: [PrivacyConfigType]? = nil) {
        guard let configurationSet else { return }
        store.replace(with: configurationSet)
    }

    public static func config(_ configuration: PrivacyConfigType? = nil) {
        guard let configuration else { return }
        store.append(configuration)
    }

    static func get() -> [PrivacyConfigType] {
        store.all()
    }

    /// Changes the old settings into a ``PrivacyScreenConfiguration``.
    public static func asConfiguration() -> PrivacyScreenConfiguration {
        var message: String?
        var image: UIImage?

        for item in store.all() {
            switch item {
            case .recordingWarningMessage(let value): message = value
            case .recordingWarningImage(let value):   image = value
            case .none:                               break
            }
        }

        guard message != nil || image != nil else { return .default }
        return PrivacyScreenConfiguration(
            captureOverlay: .init(message: message, image: image)
        )
    }
}

@available(*, deprecated)
private final class PrivacyConfigStore: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [PrivacyConfigType] = []

    func replace(with newItems: [PrivacyConfigType]) {
        lock.lock(); defer { lock.unlock() }
        items = newItems
    }

    func append(_ item: PrivacyConfigType) {
        lock.lock(); defer { lock.unlock() }
        items.append(item)
    }

    func all() -> [PrivacyConfigType] {
        lock.lock(); defer { lock.unlock() }
        return items
    }
}

#endif
