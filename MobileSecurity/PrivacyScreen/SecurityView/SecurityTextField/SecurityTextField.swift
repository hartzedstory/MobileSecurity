//
//  SecurityTextField.swift
//  PrivacyScreen
//
//  Created by Perseverance on 4/26/26.
//

import UIKit

final class SecurityTextField: UITextField {
    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    // MARK: - Setup

    private func setup() {
        isSecureTextEntry = true
        isUserInteractionEnabled = true
        tintColor = .clear
        delegate = self
    }
    
    weak var originalSuperview: UIView?
    var originalIndex: Int = 0
    var originalFrame: CGRect = .zero
    
    // MARK: - Public

    func attach(to view: UIView) {
        guard superview == nil else { return }
        guard let parentView = view.superview else { return }
        let index = parentView.subviews.firstIndex(of: view) ?? parentView.subviews.count
        frame = view.frame
        parentView.insertSubview(self, at: index)
        layoutIfNeeded()

        guard let secureInnerView = subviews.first else {
            removeFromSuperview()
            return
        }

        secureInnerView.isUserInteractionEnabled = true
        secureInnerView.frame = bounds
        secureInnerView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        secureInnerView.tintColor = parentView.tintColor
        secureInnerView.addSubview(view)
        view.frame = secureInnerView.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]

    }
    
    func attachToWindow(_ window: UIWindow) {
        guard superview == nil else { return }
        frame = window.bounds
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(self)

        // Defer to next run loop: ensures the window's rootViewController view
        // is loaded and UITextField's secure inner view has been created.
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window else { return }
            self.layoutIfNeeded()

            guard let secureInnerView = self.subviews.first else {
                self.removeFromSuperview()
                return
            }
            secureInnerView.isUserInteractionEnabled = true
            secureInnerView.frame = self.bounds
            secureInnerView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            secureInnerView.tintColor = window.tintColor
            window.subviews
                .filter { $0 !== self }
                .forEach { secureInnerView.addSubview($0) }
        }
    }

    func detachFromWindow() {
        guard let window = superview as? UIWindow else { return }
        guard let secureInnerView = subviews.first else {
            removeFromSuperview()
            return
        }
        let views = secureInnerView.subviews
        views.forEach { window.addSubview($0) }
        removeFromSuperview()
    }

    func attachViewController(rootView: UIView) {
        guard superview == nil else { return }

        frame = rootView.bounds
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        rootView.addSubview(self)
        layoutIfNeeded()

        guard let secureInnerView = subviews.first else {
            removeFromSuperview()
            return
        }
        
        secureInnerView.isUserInteractionEnabled = true
        secureInnerView.frame = bounds
        secureInnerView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        secureInnerView.tintColor = rootView.tintColor
        rootView.subviews
            .filter { $0 !== self }
            .forEach { secureInnerView.addSubview($0) }
    }

    func detachFromView() {
        guard let secureInnerView = subviews.first else {
            removeFromSuperview()
            return
        }
        let restoredViews = secureInnerView.subviews

        if let parentView = originalSuperview {
            restoredViews.forEach { view in
                parentView.insertSubview(view, at: originalIndex)
                view.frame = originalFrame
            }
        }

        removeFromSuperview()

        originalSuperview = nil
        originalIndex = 0
        originalFrame = .zero
    }
    
    func detachFromViewController() {
        guard let rootView = superview else { return }
        guard let secureInnerView = subviews.first else {
            removeFromSuperview()
            return
        }
        let views = secureInnerView.subviews
        views.forEach { rootView.addSubview($0) }
        removeFromSuperview()
    }
}

extension SecurityTextField: UITextFieldDelegate {
    func textFieldShouldBeginEditing(_ textField: UITextField) -> Bool {
        return false
    }
}
