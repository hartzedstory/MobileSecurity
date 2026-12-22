//
//  SecurityView.swift
//  DemoSecurityScreenshot
//
//  Created by Perseverance on 4/26/26.
//

import UIKit

protocol SecurityView {
    func enableSecurity(atWindow: UIWindow)
    func enableSecurity(atView: UIView)
    func enableSecurity(atViewController: UIViewController, additionalConfig: PrivacyConfig?)
    func disableSecurity()
}

// MARK: - Implementation

class SecurityViewImplementation: SecurityView {
    private var blurView: UIVisualEffectView?
    private var recordingObservation: NSKeyValueObservation?
    private let securityViewOverlay = SecurityTextField()

    // MARK: - Enable

    public func enableSecurity(atWindow window: UIWindow) {
        securityViewOverlay.attachToWindow(window)
    }

    public func enableSecurity(atView view: UIView) {
        securityViewOverlay.attach(to: view)
    }

    public func enableSecurity(atViewController vc: UIViewController, additionalConfig: PrivacyConfig? = nil) {
        guard let rootView = vc.view else {
            fatalError("Current ViewController `\(vc)` does not init with a root view.")
        }
        securityViewOverlay.attachViewController(rootView: rootView)
        if additionalConfig != nil {
            overlayMessage()
        }
    }

    // MARK: - Disable

    public func disableSecurity() {
        if securityViewOverlay.superview is UIWindow {
            securityViewOverlay.detachFromWindow()
        } else if securityViewOverlay.originalSuperview != nil {
            securityViewOverlay.detachFromView()
        } else {
            securityViewOverlay.detachFromViewController()
        }
    }
}

extension SecurityViewImplementation {

    
    public func overlayMessage() {
        recordingObservation = UIScreen.main.observe(\UIScreen.isCaptured, options: [.new, .initial]) { [weak self] _, change in
            let isRecording = change.newValue ?? false
            if isRecording {
                self?.addBlurView()
            } else {
                self?.removeBlurView()
            }
        }
    }

    private func addBlurView() {
        let config = PrivacyConfig.get()
        var message: String? = nil
        var image: UIImage? = nil

        for item in config {
            switch item {
            case .recordingWarningMessage(let msg): message = msg
            case .recordingWarningImage(let img):   image = img
            case .none: break
            }
        }

        let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .regular))
        blurView.frame = UIScreen.main.bounds

        let stackView = UIStackView()
        stackView.axis = .vertical
        stackView.alignment = .center
        stackView.spacing = 16
        stackView.translatesAutoresizingMaskIntoConstraints = false
        blurView.contentView.addSubview(stackView)

        if let image {
            let imageView = UIImageView(image: image)
            imageView.contentMode = .scaleAspectFit
            imageView.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                imageView.widthAnchor.constraint(equalToConstant: 120),
                imageView.heightAnchor.constraint(equalToConstant: 120)
            ])
            stackView.addArrangedSubview(imageView)
        }

        if let message {
            let label = UILabel()
            label.text = message
            label.font = .boldSystemFont(ofSize: 18)
            label.textColor = .black
            label.numberOfLines = 0
            label.textAlignment = .center
            stackView.addArrangedSubview(label)
        }

        NSLayoutConstraint.activate([
            stackView.centerXAnchor.constraint(equalTo: blurView.contentView.centerXAnchor),
            stackView.centerYAnchor.constraint(equalTo: blurView.contentView.centerYAnchor),
            stackView.leadingAnchor.constraint(equalTo: blurView.contentView.leadingAnchor, constant: 24),
            stackView.trailingAnchor.constraint(equalTo: blurView.contentView.trailingAnchor, constant: -24)
        ])

        self.blurView = blurView
        UIApplication.shared.windows.first { $0.isKeyWindow }?.addSubview(blurView)
    }
    
    private func removeBlurView() {
        blurView?.removeFromSuperview()
        blurView = nil
    }
}

