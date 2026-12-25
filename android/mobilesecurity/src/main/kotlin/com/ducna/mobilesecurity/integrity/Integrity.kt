package com.ducna.mobilesecurity.integrity

import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.Debug
import java.io.File

/**
 * Runs device-integrity probes.
 *
 * Every probe is best-effort: a root that actively hides itself (Magisk
 * DenyList, Shamiko, Zygisk modules) can defeat any single one of them, so treat
 * the result as a signal, not a guarantee. For a verdict you can rely on
 * server-side, pair this with the Play Integrity API.
 *
 * All probes are read-only — nothing is written to disk and no process is spawned
 * apart from `getprop`, which is read through the system properties API rather
 * than a shell.
 *
 * @param trustedInstallers package names accepted by [IntegrityCheck.SIDELOADED].
 */
class Integrity(
    private val trustedInstallers: Set<String> = IntegrityCheck.DEFAULT_TRUSTED_INSTALLERS
) {

    /**
     * Runs [checks] and stops at the first failure.
     *
     * @return [IntegrityViolation.Secured] when every requested probe passes.
     */
    fun evaluate(
        context: Context,
        checks: Set<IntegrityCheck> = IntegrityCheck.ALL
    ): IntegrityViolation {
        for (violation in EVALUATION_ORDER) {
            if (violation.check in checks && probe(violation, context)) {
                return IntegrityViolation.Insecure(violation)
            }
        }
        return IntegrityViolation.Secured
    }

    /**
     * Runs [checks] and collects every failure instead of stopping at the first.
     *
     * Useful for telemetry and for working out which probe fires on a given device.
     */
    fun audit(
        context: Context,
        checks: Set<IntegrityCheck> = IntegrityCheck.ALL
    ): IntegrityReport = IntegrityReport(
        violations = EVALUATION_ORDER.filter { it.check in checks && probe(it, context) },
        checksPerformed = checks
    )

    private fun probe(violation: IntegrityViolationType, context: Context): Boolean =
        when (violation) {
            IntegrityViolationType.EMULATOR -> isEmulator()
            IntegrityViolationType.ROOT_BINARIES -> hasRootBinary()
            IntegrityViolationType.SUSPICIOUS_APP -> hasSuspiciousApp(context)
            IntegrityViolationType.SUSPICIOUS_SYSTEM_PATH -> hasSuspiciousSystemPath()
            IntegrityViolationType.WRITABLE_SYSTEM_PATH -> hasWritableSystemPath()
            IntegrityViolationType.TEST_KEYS -> hasTestKeys()
            IntegrityViolationType.DANGEROUS_PROPERTY -> hasDangerousProperty()
            IntegrityViolationType.INJECTED_LIBRARY -> hasInjectedLibrary()
            IntegrityViolationType.DEBUGGER -> isDebuggerAttached(context)
            IntegrityViolationType.SIDELOADED -> isSideloaded(context)
            IntegrityViolationType.SELINUX_PERMISSIVE -> isSelinuxPermissive()
            IntegrityViolationType.UNKNOWN -> false
        }

    // region Probes

    /**
     * Looks for the build fingerprints, hardware names and device files that
     * emulators leave behind.
     */
    fun isEmulator(): Boolean {
        val fingerprint = Build.FINGERPRINT.orEmpty()
        val byBuild = fingerprint.startsWith("generic") ||
            fingerprint.startsWith("unknown") ||
            fingerprint.contains("generic") && fingerprint.contains("test-keys") ||
            Build.MODEL.contains("google_sdk", ignoreCase = true) ||
            Build.MODEL.contains("Emulator", ignoreCase = true) ||
            Build.MODEL.contains("Android SDK built for", ignoreCase = true) ||
            Build.MANUFACTURER.contains("Genymotion", ignoreCase = true) ||
            Build.BRAND.startsWith("generic") && Build.DEVICE.startsWith("generic") ||
            Build.PRODUCT.equals("google_sdk", ignoreCase = true) ||
            Build.HARDWARE.contains("goldfish", ignoreCase = true) ||
            Build.HARDWARE.contains("ranchu", ignoreCase = true) ||
            Build.HARDWARE.contains("vbox", ignoreCase = true)

        if (byBuild) return true

        return EMULATOR_FILES.any { exists(it) }
    }

    /** Looks for a `su`-like binary in the usual locations and on `PATH`. */
    fun hasRootBinary(): Boolean {
        if (ROOT_BINARY_PATHS.any { exists(it) }) return true

        val path = System.getenv("PATH").orEmpty()
        if (path.isEmpty()) return false
        return path.split(File.pathSeparatorChar)
            .any { dir -> ROOT_BINARY_NAMES.any { exists("$dir/$it") } }
    }

    /** Looks for installed root managers, hooking frameworks and analysis tools. */
    fun hasSuspiciousApp(context: Context): Boolean {
        val packageManager = context.packageManager
        return SUSPICIOUS_PACKAGES.any { isInstalled(packageManager, it) }
    }

    fun hasSuspiciousSystemPath(): Boolean = SUSPICIOUS_SYSTEM_PATHS.any { exists(it) }

    /**
     * Reads `/proc/self/mounts` to see whether a partition that ships read-only
     * has been remounted read-write.
     *
     * Reading the mount table is preferred over attempting a write, which would
     * need `/system` access the app does not have and could leave a file behind.
     */
    fun hasWritableSystemPath(): Boolean {
        val mounts = readFileOrNull("/proc/self/mounts") ?: return false
        return mounts.lineSequence().any { line ->
            val fields = line.split(' ')
            if (fields.size < 4) return@any false
            val mountPoint = fields[1]
            val options = fields[3].split(',')
            mountPoint in READ_ONLY_MOUNT_POINTS && "rw" in options
        }
    }

    /** Release builds are signed with release keys; `test-keys` means an unofficial build. */
    fun hasTestKeys(): Boolean = Build.TAGS?.contains("test-keys") == true

    /** Reads the build properties that a production image always leaves secure. */
    fun hasDangerousProperty(): Boolean =
        systemProperty("ro.debuggable") == "1" ||
            systemProperty("ro.secure") == "0" ||
            systemProperty("service.adb.root") == "1"

    /** Scans this process's memory map for a mapped hooking framework. */
    fun hasInjectedLibrary(): Boolean {
        val maps = readFileOrNull("/proc/self/maps") ?: return false
        return INJECTION_LIBRARY_NAMES.any { maps.contains(it, ignoreCase = true) }
    }

    /** A debugger attached at runtime, or an app shipped with the debuggable flag set. */
    fun isDebuggerAttached(context: Context): Boolean {
        if (Debug.isDebuggerConnected() || Debug.waitingForDebugger()) return true
        val flags = context.applicationInfo.flags
        return flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
    }

    /** Compares the recorded installer against [trustedInstallers]. */
    fun isSideloaded(context: Context): Boolean {
        val installer = installerPackageName(context) ?: return true
        return installer !in trustedInstallers
    }

    /** SELinux `Enforcing` is the production state; anything else is a weakened device. */
    fun isSelinuxPermissive(): Boolean {
        val enforce = readFileOrNull("/sys/fs/selinux/enforce")?.trim()
        if (enforce != null) return enforce == "0"
        // The node is unreadable on some devices; fall back to the build property.
        return systemProperty("ro.boot.selinux").equals("permissive", ignoreCase = true)
    }

    // endregion

    // region Helpers

    private fun installerPackageName(context: Context): String? = try {
        val packageManager = context.packageManager
        val packageName = context.packageName
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            packageManager.getInstallSourceInfo(packageName).installingPackageName
        } else {
            @Suppress("DEPRECATION")
            packageManager.getInstallerPackageName(packageName)
        }
    } catch (_: Exception) {
        null
    }

    private fun isInstalled(packageManager: PackageManager, packageName: String): Boolean = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, 0)
        }
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    } catch (_: Exception) {
        false
    }

    private fun exists(path: String): Boolean = try {
        File(path).exists()
    } catch (_: SecurityException) {
        false
    }

    private fun readFileOrNull(path: String): String? = try {
        val file = File(path)
        if (file.canRead()) file.readText() else null
    } catch (_: Exception) {
        null
    }

    /**
     * Reads a system property through reflection on `android.os.SystemProperties`.
     *
     * Spawning `getprop` would be both slower and trivially hookable; the hidden
     * API is read-only and has been stable since API 1. Returns `null` when the
     * platform blocks the call.
     */
    @SuppressLint("PrivateApi")
    private fun systemProperty(key: String): String? = try {
        val systemProperties = Class.forName("android.os.SystemProperties")
        val get = systemProperties.getMethod("get", String::class.java)
        (get.invoke(null, key) as? String)?.takeIf { it.isNotEmpty() }
    } catch (_: Throwable) {
        null
    }

    // endregion

    // Every `/data/...` literal below is a root-binary or root-manager location on
    // the system image, not app storage, so Context.getFilesDir() does not apply.
    @SuppressLint("SdCardPath")
    internal companion object {

        /** Cheapest-first probe order: in-memory build fields before any file I/O. */
        val EVALUATION_ORDER = listOf(
            IntegrityViolationType.EMULATOR,
            IntegrityViolationType.TEST_KEYS,
            IntegrityViolationType.DEBUGGER,
            IntegrityViolationType.DANGEROUS_PROPERTY,
            IntegrityViolationType.SELINUX_PERMISSIVE,
            IntegrityViolationType.ROOT_BINARIES,
            IntegrityViolationType.SUSPICIOUS_SYSTEM_PATH,
            IntegrityViolationType.SUSPICIOUS_APP,
            IntegrityViolationType.INJECTED_LIBRARY,
            IntegrityViolationType.WRITABLE_SYSTEM_PATH,
            IntegrityViolationType.SIDELOADED
        )

        val READ_ONLY_MOUNT_POINTS = setOf("/system", "/system_ext", "/vendor", "/product", "/odm")

        val ROOT_BINARY_NAMES = listOf("su", "magisk", "magiskpolicy", "busybox", "supolicy")

        val ROOT_BINARY_PATHS = listOf(
            "/system/bin/su",
            "/system/xbin/su",
            "/system/sbin/su",
            "/sbin/su",
            "/su/bin/su",
            "/vendor/bin/su",
            "/data/local/su",
            "/data/local/bin/su",
            "/data/local/xbin/su",
            "/system/bin/failsafe/su",
            "/system/bin/.ext/.su",
            "/system/usr/we-need-root/su-backup",
            "/system/xbin/mu",
            "/system/bin/magisk",
            "/sbin/magisk",
            "/data/adb/magisk",
            "/system/xbin/busybox",
            "/system/bin/busybox"
        )

        val SUSPICIOUS_SYSTEM_PATHS = listOf(
            // Root managers
            "/system/app/Superuser.apk",
            "/system/app/SuperSU",
            "/system/app/Kinguser.apk",
            "/system/etc/init.d",
            "/system/etc/.installed_su_daemon",
            "/system/.supersu",

            // Magisk
            "/data/adb/magisk",
            "/data/adb/magisk.db",
            "/data/adb/modules",
            "/data/adb/ksu",            // KernelSU
            "/data/adb/ap",             // APatch
            "/cache/magisk.log",
            "/sbin/.magisk",
            "/debug_ramdisk/.magisk",

            // Xposed / LSPosed
            "/system/framework/XposedBridge.jar",
            "/system/lib/libxposed_art.so",
            "/system/lib64/libxposed_art.so",
            "/data/data/de.robv.android.xposed.installer",

            // Generic traces
            "/dev/com.koushikdutta.superuser.daemon",
            "/system/xbin/daemonsu"
        )

        val SUSPICIOUS_PACKAGES = listOf(
            // Root managers
            "com.topjohnwu.magisk",
            "io.github.huskydg.magisk",
            "me.weishu.kernelsu",
            "me.bmax.apatch",
            "eu.chainfire.supersu",
            "com.koushikdutta.superuser",
            "com.noshufou.android.su",
            "com.thirdparty.superuser",
            "com.yellowes.su",

            // Hooking frameworks
            "de.robv.android.xposed.installer",
            "org.lsposed.manager",
            "io.va.exposed",
            "com.saurik.substrate",

            // Root cloaking and hiding
            "com.devadvance.rootcloak",
            "com.devadvance.rootcloakplus",
            "com.formyhm.hideroot",
            "com.amphoras.hidemyroot",
            "com.zachspong.temprootremovejb",

            // Tamper and analysis tools
            "com.chelpus.lackypatch",
            "com.ramdroid.appquarantine",
            "com.android.vending.billing.InAppBillingService.LUCK",
            "com.dimonvideo.luckypatcher",
            "com.guoshi.httpcanary",
            "com.minhui.networkcapture"
        )

        val INJECTION_LIBRARY_NAMES = listOf(
            "frida",
            "frida-agent",
            "frida-gadget",
            "gum-js-loop",
            "gmain",
            "libsubstrate",
            "substrate",
            "xposed",
            "libriru",
            "zygisk",
            "libmemtrack_real"
        )

        val EMULATOR_FILES = listOf(
            "/dev/socket/qemud",
            "/dev/qemu_pipe",
            "/dev/goldfish_pipe",
            "/system/lib/libc_malloc_debug_qemu.so",
            "/sys/qemu_trace",
            "/system/bin/qemu-props",
            "/dev/socket/genyd",
            "/dev/socket/baseband_genyd"
        )
    }
}
