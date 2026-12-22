//
//  MobileSecurityManager.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/26/26.
//

import UIKit

public class PrivacyApplication {
    private static let integrityModule = Integrity()
    
    @discardableResult
    public static func validateSecurity(showAlert: Bool = false) -> IntegrityViolation {
        if integrityModule.isSimulator() {
            handlingUnsafeCases(.simulator, showAlert: showAlert)
            return .insecured(.simulator)
        }
        
        let evaluateSecurity = integrityModule.isSecured()
        switch evaluateSecurity.0 {
        case true:
            return .secured
        case false:
            handlingUnsafeCases(evaluateSecurity.1 ?? .unknown, showAlert: showAlert)
            return .insecured(evaluateSecurity.1 ?? .unknown)
        }
    }
    
    private static func handlingUnsafeCases(_ violation: IntegrityViolationType, showAlert: Bool ) {
        if showAlert {
            let alert = UIAlertController(title: "Cảnh báo bảo mật",
                                          message: violation.message,
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Thoát ứng dụng", style: .destructive, handler: { _ in
                suspendApplication()
            }))
            
            print(UIViewController.presentingViewController())
            UIViewController.presentingViewController()?.present(alert, animated: true)
        } else {
            suspendApplication()
        }
    }
    
    private static func suspendApplication() {
        UIControl().sendAction(#selector(URLSessionTask.suspend), to: UIApplication.shared, for: nil)
        Timer.scheduledTimer(withTimeInterval: 0.2, repeats: false) {_ in
            exit(0)
        }
    }
}

public class PrivacyScreen {
    
    private static let securityOverlay = SecurityViewImplementation()
    
    public static func enableSecurity(at window: UIWindow) {
        securityOverlay.enableSecurity(atWindow: window)
    }

    public static func enableSecurity(at view: UIView) {
        securityOverlay.enableSecurity(atView: view)
    }
    
    public static func enableSecurity(at vc: UIViewController,
                                      additionalConfig: PrivacyConfig? = nil
    ) {
        securityOverlay.enableSecurity(atViewController: vc)
    }
    
    
    public static func disableSecurity() {
        securityOverlay.disableSecurity()
    }
    
}

//MARK: PrivacyConfig

public enum PrivacyConfigType {
    case recordingWarningMessage(String)
    case recordingWarningImage(UIImage)
    case none
}

public class PrivacyConfig {
    static var configuration: [PrivacyConfigType] = []
    
    public static func config(_ configurationSet: [PrivacyConfigType]? = nil) {
        if let configurationSet {
            self.configuration = configurationSet
        }
    }
    
    public static func config(_ configuration: PrivacyConfigType? = nil) {
        if let configuration {
            self.configuration.append(configuration)
        }
    }
    
    static func get() -> [PrivacyConfigType] {
        return configuration
    }
}
