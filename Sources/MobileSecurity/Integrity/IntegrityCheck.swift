//
//  IntegrityCheck.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/26/26.
//

import Foundation

/// The device integrity checks that ``Integrity`` can run.
///
/// Make a set for each build. A debug build usually uses ``device``, so the
/// Simulator stays usable. A release build uses ``all``.
///
/// ```swift
/// #if DEBUG
/// MobileSecurity.configuration.checks = .device
/// #else
/// MobileSecurity.configuration.checks = .all
/// #endif
/// ```
public struct IntegrityCheck: OptionSet, Sendable, Hashable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    /// The app operates in the iOS Simulator and not on real hardware.
    public static let simulator = IntegrityCheck(rawValue: 1 << 0)

    /// A package manager (Cydia, Sileo, Zebra) replies to its URL scheme.
    ///
    /// - Important: `canOpenURL(_:)` gives a correct reply only for a declared
    ///   scheme. Refer to ``IntegrityCheck/sideloadQuerySchemes``.
    public static let sideloaded = IntegrityCheck(rawValue: 1 << 1)

    /// A known jailbreak app or sideload app is on the disk.
    public static let suspiciousApps = IntegrityCheck(rawValue: 1 << 2)

    /// A path that is only on a changed system.
    public static let suspiciousSystemPaths = IntegrityCheck(rawValue: 1 << 3)

    /// The process can make a file outside of its sandbox.
    public static let writableSystemPaths = IntegrityCheck(rawValue: 1 << 4)

    /// A symbolic link is in the position of a system directory.
    public static let suspiciousSymlinks = IntegrityCheck(rawValue: 1 << 5)

    /// A code injection library is in this process, or the process can load it.
    public static let injectedLibraries = IntegrityCheck(rawValue: 1 << 6)

    /// The process can do `fork()`. The iOS sandbox usually prevents this.
    public static let forkable = IntegrityCheck(rawValue: 1 << 7)

    /// All the checks.
    public static let all: IntegrityCheck = [
        .simulator, .sideloaded, .suspiciousApps, .suspiciousSystemPaths,
        .writableSystemPaths, .suspiciousSymlinks, .injectedLibraries, .forkable
    ]

    /// All the checks except ``simulator``. Use this during development.
    public static let device: IntegrityCheck = all.subtracting(.simulator)

    /// The URL schemes that the ``sideloaded`` check uses.
    ///
    /// Add them to `LSApplicationQueriesSchemes` in `Info.plist`. If you do not,
    /// the check cannot find a fault.
    public static let sideloadQuerySchemes = ["cydia", "sileo", "zbra", "filza", "undecimus", "activator"]
}
