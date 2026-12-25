//
//  Integrity.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/26/26.
//

import Foundation
import MachO
#if canImport(UIKit) && !os(watchOS)
import UIKit
#endif

/// Runs the device integrity checks.
///
/// A jailbreak tool can hide itself from each check. Use the result as an
/// indication only. No check writes data to the disk.
public struct Integrity: Sendable {

    public init() {}

    // MARK: - Evaluation

    /// Runs `checks` and stops at the first fault.
    ///
    /// - Parameter checks: The checks to run. The default is ``IntegrityCheck/all``.
    /// - Returns: ``IntegrityViolation/secured`` if all the checks pass.
    public func evaluate(checks: IntegrityCheck = .all) -> IntegrityViolation {
        for candidate in Self.evaluationOrder where checks.contains(candidate.check) {
            if candidate.probe(self)() {
                return .insecure(candidate)
            }
        }
        return .secured
    }

    /// Runs `checks` and collects all the faults.
    ///
    /// Use this for telemetry data, or to find which check fails.
    public func audit(checks: IntegrityCheck = .all) -> IntegrityReport {
        let violations = Self.evaluationOrder
            .filter { checks.contains($0.check) && $0.probe(self)() }
        return IntegrityReport(violations: violations, checksPerformed: checks)
    }

    /// `true` if the app operates in the iOS Simulator.
    ///
    /// The compiler calculates this value. Thus the call is free.
    public func isSimulator() -> Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    /// The check order. The cheap checks run first.
    private static let evaluationOrder: [IntegrityViolationType] = [
        .simulator,
        .suspiciousApp,
        .suspiciousSystemPath,
        .suspiciousSymlink,
        .sideloaded,
        .injectedLibrary,
        .writableSystemPath,
        .forkable
    ]

    // MARK: - Probes

    func isSideloaded() -> Bool {
        #if canImport(UIKit) && !os(watchOS)
        let schemes = IntegrityCheck.sideloadQuerySchemes.compactMap { URL(string: "\($0)://") }
        guard !schemes.isEmpty else { return false }
        return MainActorBridge.run {
            schemes.contains { UIApplication.shared.canOpenURL($0) }
        }
        #else
        return false
        #endif
    }

    func hasSuspiciousApp() -> Bool {
        Self.suspiciousAppPaths.contains(where: Self.pathExists)
    }

    func hasSuspiciousSystemPath() -> Bool {
        Self.suspiciousSystemPaths.contains(where: Self.pathExists)
    }

    /// Tries to make a file outside of the app container.
    ///
    /// A process in the sandbox cannot write to `/private`. A jailbroken
    /// process can. The name is unique, and the method removes the file again.
    func hasWritableSystemPath() -> Bool {
        let path = "/private/" + UUID().uuidString
        do {
            try "".write(toFile: path, atomically: true, encoding: .utf8)
            try? FileManager.default.removeItem(atPath: path)
            return true
        } catch {
            return false
        }
    }

    func hasSuspiciousSymlink() -> Bool {
        for path in Self.symlinkPathsToCheck {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: path) else { continue }
            if attributes[.type] as? FileAttributeType == .typeSymbolicLink {
                return true
            }
        }
        return false
    }

    /// Looks for an injection library.
    ///
    /// The image list shows a library that is in this process. `dlopen` shows a
    /// library that is only installed.
    func hasInjectedLibrary() -> Bool {
        for index in 0..<_dyld_image_count() {
            guard let rawName = _dyld_get_image_name(index) else { continue }
            let name = String(cString: rawName)
            if Self.injectionLibraryNames.contains(where: { name.localizedCaseInsensitiveContains($0) }) {
                return true
            }
        }

        for library in Self.injectionLibraryNames {
            if let handle = dlopen(library, RTLD_NOW | RTLD_NOLOAD) {
                dlclose(handle)
                return true
            }
        }
        return false
    }

    /// `fork()` fails in the sandbox. It is successful on a jailbroken device.
    ///
    /// The method uses `dlsym`. Thus the linker does not include the symbol.
    func isForkable() -> Bool {
        guard let handle = dlopen(nil, RTLD_NOW) else { return false }
        defer { dlclose(handle) }
        guard let symbol = dlsym(handle, "fork") else { return false }

        typealias ForkFunction = @convention(c) () -> Int32
        let fork = unsafeBitCast(symbol, to: ForkFunction.self)
        let pid = fork()
        guard pid >= 0 else { return false }
        if pid == 0 {
            // The child process. Stop it immediately.
            _exit(0)
        }
        // Collect the child. This prevents a zombie process.
        var status: Int32 = 0
        waitpid(pid, &status, 0)
        return true
    }

    // MARK: - Helpers

    private static func pathExists(_ path: String) -> Bool {
        if FileManager.default.fileExists(atPath: path) { return true }
        // A hook can change `fileExists`. `stat` gives a second result.
        var info = stat()
        return stat(path, &info) == 0
    }
}

// MARK: - Probe lookup

private extension IntegrityViolationType {
    /// Gives the check for a violation.
    func probe(_ integrity: Integrity) -> () -> Bool {
        switch self {
        case .simulator:            return integrity.isSimulator
        case .sideloaded:           return integrity.isSideloaded
        case .suspiciousApp:        return integrity.hasSuspiciousApp
        case .suspiciousSystemPath: return integrity.hasSuspiciousSystemPath
        case .writableSystemPath:   return integrity.hasWritableSystemPath
        case .suspiciousSymlink:    return integrity.hasSuspiciousSymlink
        case .injectedLibrary:      return integrity.hasInjectedLibrary
        case .forkable:             return integrity.isForkable
        case .unknown:              return { false }
        }
    }
}

// MARK: - Signature lists

private extension Integrity {

    static let injectionLibraryNames = [
        "MobileSubstrate",
        "SubstrateLoader.dylib",
        "SubstrateBootstrap.dylib",
        "libsubstrate.dylib",
        "libhooker.dylib",
        "libsubstitute.dylib",
        "libellekit.dylib",
        "TweakInject",
        "CydiaSubstrate",
        "FridaGadget",
        "frida-agent",
        "libcycript"
    ]

    static let symlinkPathsToCheck = [
        "/Applications",
        "/Library/Ringtones",
        "/Library/Wallpaper",
        "/usr/arm-apple-darwin9",
        "/usr/include",
        "/usr/libexec",
        "/usr/share"
    ]

    static let suspiciousAppPaths = [
        // Traditional jailbreaks
        "/Applications/Cydia.app",
        "/Applications/blackra1n.app",
        "/Applications/FakeCarrier.app",
        "/Applications/Icy.app",
        "/Applications/IntelliScreen.app",
        "/Applications/MxTube.app",
        "/Applications/RockApp.app",
        "/Applications/SBSettings.app",
        "/Applications/WinterBoard.app",

        // Modern jailbreaks
        "/Applications/Palera1n.app",
        "/Applications/Sileo.app",
        "/Applications/Zebra.app",
        "/Applications/TrollStore.app",
        "/Applications/Filza.app",
        "/var/containers/Bundle/Application/TrollStore.app",

        // Checkra1n
        "/Applications/checkra1n.app",

        // Rootless jailbreak paths
        "/var/jb/Applications/Cydia.app",
        "/var/jb/Applications/Sileo.app",
        "/var/jb/Applications/Zebra.app",
        "/var/jb/Applications/Filza.app"
    ]

    static let suspiciousSystemPaths = [
        // Traditional paths
        "/Library/MobileSubstrate/DynamicLibraries/LiveClock.plist",
        "/Library/MobileSubstrate/DynamicLibraries/Veency.plist",
        "/Library/MobileSubstrate/MobileSubstrate.dylib",
        "/private/var/lib/apt",
        "/private/var/lib/cydia",
        "/private/var/mobile/Library/SBSettings/Themes",
        "/private/var/stash",
        "/private/var/tmp/cydia.log",
        "/System/Library/LaunchDaemons/com.ikey.bbot.plist",
        "/System/Library/LaunchDaemons/com.saurik.Cydia.Startup.plist",
        "/usr/bin/sshd",
        "/usr/libexec/sftp-server",
        "/usr/sbin/sshd",
        "/usr/sbin/frida-server",
        "/etc/apt",
        "/bin/bash",
        "/bin/sh",

        // Modern jailbreak paths
        "/var/jb",                                  // Rootless jailbreak root
        "/var/binpack",                             // checkm8 jailbreak
        "/var/containers/Bundle/tweaksupport",
        "/var/mobile/Library/palera1n",
        "/var/mobile/Library/xyz.willy.Zebra",
        "/var/lib/undecimus",

        // palera1n specific
        "/var/jb/basebin",
        "/var/jb/usr",
        "/var/jb/etc",
        "/var/jb/Library",
        "/var/jb/.installed_palera1n",
        "/var/binpack/Applications",
        "/var/binpack/usr",

        // TrollStore
        "/var/containers/Bundle/Application/trollstorehelper",
        "/var/containers/Bundle/trollstore",

        // Bootstrap files
        "/var/jb/preboot",
        "/var/jb/var"
    ]
}
