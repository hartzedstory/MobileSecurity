//
//  UIViewControllerExtension.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/27/26.
//

import UIKit

extension UIViewController {
    static func presentingViewController() -> UIViewController? {
        if Thread.isMainThread {
            return topMost(of: keyWindow?.rootViewController)
        } else {
            return DispatchQueue.main.sync {
                topMost(of: keyWindow?.rootViewController)
            }
        }
    }

    static var keyWindow: UIWindow? {
        return UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap({ $0.windows })
            .first(where: { !$0.isHidden })
    }

    private static func topMost(of viewController: UIViewController?) -> UIViewController? {
        if let presented = viewController?.presentedViewController {
            return topMost(of: presented)
        }
        if let nav = viewController as? UINavigationController {
            return topMost(of: nav.visibleViewController)
        }
        if let tab = viewController as? UITabBarController {
            return topMost(of: tab.selectedViewController)
        }
        return viewController
    }
}
