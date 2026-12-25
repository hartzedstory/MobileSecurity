//
//  LocalizedString.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/27/26.
//

import Foundation

/// Finds the messages of the package.
///
/// The method reads the main bundle of the app first. Thus an app can replace a
/// message. If the key is absent there, the method reads the package bundle.
enum LocalizedString {

    static func violationMessage(for violation: IntegrityViolationType) -> String {
        localized("MobileSecurity.violation.\(violation.rawValue)")
    }

    static func localized(_ key: String) -> String {
        let appValue = Bundle.main.localizedString(forKey: key, value: Self.missing, table: nil)
        if appValue != Self.missing {
            return appValue
        }
        return Bundle.module.localizedString(forKey: key, value: key, table: nil)
    }

    private static let missing = "__mobilesecurity_missing__"
}
