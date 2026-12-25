//
//  UIViewController+TopMost.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/27/26.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

extension UIApplication {

    /// The window for an alert or a privacy cover.
    ///
    /// The property gives the key window of an active scene first.
    @MainActor
    static var activeKeyWindow: UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }

        let orderedScenes = scenes.sorted { lhs, rhs in
            activationRank(lhs.activationState) < activationRank(rhs.activationState)
        }

        for scene in orderedScenes {
            if let keyWindow = scene.windows.first(where: { $0.isKeyWindow }) {
                return keyWindow
            }
            if let visible = scene.windows.first(where: { !$0.isHidden }) {
                return visible
            }
        }
        return nil
    }

    private static func activationRank(_ state: UIScene.ActivationState) -> Int {
        switch state {
        case .foregroundActive:   return 0
        case .foregroundInactive: return 1
        case .background:         return 2
        case .unattached:         return 3
        @unknown default:         return 4
        }
    }
}

extension UIViewController {

    /// The view controller that shows an alert.
    @MainActor
    static var topMost: UIViewController? {
        topMost(of: UIApplication.activeKeyWindow?.rootViewController)
    }

    @MainActor
    private static func topMost(of viewController: UIViewController?) -> UIViewController? {
        if let presented = viewController?.presentedViewController, !presented.isBeingDismissed {
            return topMost(of: presented)
        }
        if let nav = viewController as? UINavigationController {
            return topMost(of: nav.visibleViewController) ?? nav
        }
        if let tab = viewController as? UITabBarController {
            return topMost(of: tab.selectedViewController) ?? tab
        }
        return viewController
    }
}

#endif
