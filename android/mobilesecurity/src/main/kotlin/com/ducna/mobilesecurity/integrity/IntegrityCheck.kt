package com.ducna.mobilesecurity.integrity

/**
 * The individual device-integrity probes that [Integrity] can run.
 *
 * Compose a set to decide exactly what a given build enforces. A debug build
 * usually wants [DEVICE] so that emulators stay usable, a release build [ALL].
 *
 * ```kotlin
 * MobileSecurity.configuration = MobileSecurity.configuration.copy(
 *     checks = if (BuildConfig.DEBUG) IntegrityCheck.DEVICE else IntegrityCheck.ALL
 * )
 * ```
 */
enum class IntegrityCheck {

    /** Running on an emulator rather than real hardware. */
    EMULATOR,

    /** A `su`, `magisk` or `busybox` binary is present on the filesystem or `PATH`. */
    ROOT_BINARIES,

    /** A known root, hooking or analysis app is installed. */
    SUSPICIOUS_APPS,

    /** A file path that only exists on a rooted system is readable. */
    SUSPICIOUS_SYSTEM_PATHS,

    /** A read-only system partition is mounted read-write. */
    WRITABLE_SYSTEM_PATHS,

    /** The build was signed with Android's public test keys rather than release keys. */
    TEST_KEYS,

    /** `ro.debuggable`, `ro.secure` or `service.adb.root` are set to insecure values. */
    DANGEROUS_PROPERTIES,

    /** A hooking framework is mapped into this process (`/proc/self/maps`). */
    INJECTED_LIBRARIES,

    /** A debugger is attached, or the app itself is flagged debuggable. */
    DEBUGGER,

    /** The app was installed from somewhere other than a trusted store. */
    SIDELOADED,

    /** SELinux is disabled or in permissive mode. */
    SELINUX_PERMISSIVE;

    companion object {
        /** Every available check. */
        val ALL: Set<IntegrityCheck> = values().toSet()

        /** Every check except [EMULATOR], so the library stays usable while developing. */
        val DEVICE: Set<IntegrityCheck> = ALL - EMULATOR

        /**
         * Package names accepted by the [SIDELOADED] check.
         *
         * Override with [com.ducna.mobilesecurity.MobileSecurityConfiguration.trustedInstallers]
         * when shipping through another store.
         */
        val DEFAULT_TRUSTED_INSTALLERS: Set<String> = setOf(
            "com.android.vending",        // Google Play
            "com.google.android.feedback" // Play, older devices
        )
    }
}
