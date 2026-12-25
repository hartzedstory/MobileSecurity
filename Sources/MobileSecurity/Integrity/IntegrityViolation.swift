//
//  IntegrityViolation.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/26/26.
//

import Foundation

/// The type of integrity fault.
public enum IntegrityViolationType: String, Sendable, Hashable, CaseIterable {
    /// The app operates in the iOS Simulator.
    case simulator
    /// A third-party package manager is installed.
    case sideloaded
    /// A known jailbreak app or sideload app is installed.
    case suspiciousApp
    /// A system path that must not exist is readable.
    case suspiciousSystemPath
    /// The process can write outside its sandbox.
    case writableSystemPath
    /// A symbolic link is in the position of a system directory.
    case suspiciousSymlink
    /// A code-injection library is present.
    case injectedLibrary
    /// The process can `fork()`.
    case forkable
    /// A fault with no known cause.
    case unknown

    /// The check that gives this fault.
    public var check: IntegrityCheck {
        switch self {
        case .simulator:            return .simulator
        case .sideloaded:           return .sideloaded
        case .suspiciousApp:        return .suspiciousApps
        case .suspiciousSystemPath: return .suspiciousSystemPaths
        case .writableSystemPath:   return .writableSystemPaths
        case .suspiciousSymlink:    return .suspiciousSymlinks
        case .injectedLibrary:      return .injectedLibraries
        case .forkable:             return .forkable
        case .unknown:              return []
        }
    }

    /// A localized message for the user.
    ///
    /// The package contains English and Vietnamese. To replace a message, add
    /// the key `MobileSecurity.violation.<rawValue>` to your own
    /// `Localizable.strings`.
    public var message: String {
        LocalizedString.violationMessage(for: self)
    }
}

/// The result of one integrity evaluation.
public enum IntegrityViolation: Sendable, Hashable {
    /// All the requested checks passed.
    case secured
    /// One check or more failed.
    case insecure(IntegrityViolationType)

    /// `true` if the device passed.
    public var isSecure: Bool {
        if case .secured = self { return true }
        return false
    }

    /// The check that failed.
    public var violationType: IntegrityViolationType? {
        if case .insecure(let type) = self { return type }
        return nil
    }
}

/// The result of an audit. An audit runs all the requested checks.
public struct IntegrityReport: Sendable, Hashable {
    /// All the faults, in check order.
    public let violations: [IntegrityViolationType]

    /// The checks that the audit ran.
    public let checksPerformed: IntegrityCheck

    public init(violations: [IntegrityViolationType], checksPerformed: IntegrityCheck) {
        self.violations = violations
        self.checksPerformed = checksPerformed
    }

    /// `true` if all the requested checks passed.
    public var isSecure: Bool { violations.isEmpty }

    /// The first fault. ``Integrity/evaluate(checks:)`` gives the same value.
    public var firstViolation: IntegrityViolationType? { violations.first }
}
