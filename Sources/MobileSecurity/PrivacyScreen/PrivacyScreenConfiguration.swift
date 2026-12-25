//
//  PrivacyScreenConfiguration.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/26/26.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

/// The behavior of a privacy screen.
public struct PrivacyScreenConfiguration {

    /// Moves the content into a secure canvas. The system then keeps the
    /// content out of a screenshot. The default is `true`.
    public var blocksScreenCapture: Bool

    /// Covers the window during a screen recording, an AirPlay mirror or a
    /// QuickTime capture.
    ///
    /// `nil` removes the cover.
    public var captureOverlay: CaptureOverlay?

    /// Called when the user takes a screenshot. ``blocksScreenCapture`` makes
    /// the image empty already. Use this to make a log entry.
    public var onScreenshot: (() -> Void)?

    /// Called when a capture starts or stops.
    public var onCaptureStateChange: ((Bool) -> Void)?

    public init(
        blocksScreenCapture: Bool = true,
        captureOverlay: CaptureOverlay? = nil,
        onScreenshot: (() -> Void)? = nil,
        onCaptureStateChange: ((Bool) -> Void)? = nil
    ) {
        self.blocksScreenCapture = blocksScreenCapture
        self.captureOverlay = captureOverlay
        self.onScreenshot = onScreenshot
        self.onCaptureStateChange = onCaptureStateChange
    }

    /// A capture block with no cover.
    public static var `default`: PrivacyScreenConfiguration { PrivacyScreenConfiguration() }

    /// A capture block and a blurred cover with a localized warning.
    public static func warning(message: String? = nil, image: UIImage? = nil) -> PrivacyScreenConfiguration {
        PrivacyScreenConfiguration(
            captureOverlay: CaptureOverlay(
                message: message ?? LocalizedString.localized("MobileSecurity.capture.warning"),
                image: image
            )
        )
    }

    /// The content of the cover.
    public struct CaptureOverlay {
        public var message: String?
        public var image: UIImage?
        public var blurStyle: UIBlurEffect.Style

        public init(message: String? = nil, image: UIImage? = nil, blurStyle: UIBlurEffect.Style = .systemThinMaterial) {
            self.message = message
            self.image = image
            self.blurStyle = blurStyle
        }
    }
}

#endif
