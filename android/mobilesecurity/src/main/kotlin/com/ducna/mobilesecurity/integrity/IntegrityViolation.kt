package com.ducna.mobilesecurity.integrity

import android.content.Context
import androidx.annotation.StringRes
import com.ducna.mobilesecurity.R

/** A specific way in which the device failed its integrity check. */
enum class IntegrityViolationType(
    /** The check that produces this violation, or `null` for [UNKNOWN]. */
    val check: IntegrityCheck?,
    @param:StringRes private val messageRes: Int
) {
    EMULATOR(IntegrityCheck.EMULATOR, R.string.mobilesecurity_violation_emulator),
    ROOT_BINARIES(IntegrityCheck.ROOT_BINARIES, R.string.mobilesecurity_violation_root_binaries),
    SUSPICIOUS_APP(IntegrityCheck.SUSPICIOUS_APPS, R.string.mobilesecurity_violation_suspicious_app),
    SUSPICIOUS_SYSTEM_PATH(
        IntegrityCheck.SUSPICIOUS_SYSTEM_PATHS,
        R.string.mobilesecurity_violation_suspicious_system_path
    ),
    WRITABLE_SYSTEM_PATH(
        IntegrityCheck.WRITABLE_SYSTEM_PATHS,
        R.string.mobilesecurity_violation_writable_system_path
    ),
    TEST_KEYS(IntegrityCheck.TEST_KEYS, R.string.mobilesecurity_violation_test_keys),
    DANGEROUS_PROPERTY(
        IntegrityCheck.DANGEROUS_PROPERTIES,
        R.string.mobilesecurity_violation_dangerous_property
    ),
    INJECTED_LIBRARY(IntegrityCheck.INJECTED_LIBRARIES, R.string.mobilesecurity_violation_injected_library),
    DEBUGGER(IntegrityCheck.DEBUGGER, R.string.mobilesecurity_violation_debugger),
    SIDELOADED(IntegrityCheck.SIDELOADED, R.string.mobilesecurity_violation_sideloaded),
    SELINUX_PERMISSIVE(
        IntegrityCheck.SELINUX_PERMISSIVE,
        R.string.mobilesecurity_violation_selinux_permissive
    ),
    UNKNOWN(null, R.string.mobilesecurity_violation_unknown);

    /**
     * A localized, user-facing explanation of the violation.
     *
     * English and Vietnamese ship with the library. Override any string by
     * declaring the same resource name in the host app.
     */
    fun message(context: Context): String = context.getString(messageRes)
}

/** The outcome of a single integrity evaluation. */
sealed class IntegrityViolation {

    /** Every requested check passed. */
    object Secured : IntegrityViolation()

    /** At least one check failed. */
    data class Insecure(val type: IntegrityViolationType) : IntegrityViolation()

    /** Whether the device passed. */
    val isSecure: Boolean get() = this is Secured

    /** The failing check, if any. */
    val violationType: IntegrityViolationType?
        get() = (this as? Insecure)?.type
}

/**
 * The outcome of a full audit, which runs every requested check instead of
 * stopping at the first failure.
 */
data class IntegrityReport(
    /** Every violation found, in check order. */
    val violations: List<IntegrityViolationType>,
    /** The checks that were requested when the audit ran. */
    val checksPerformed: Set<IntegrityCheck>
) {
    /** Whether every requested check passed. */
    val isSecure: Boolean get() = violations.isEmpty()

    /** The first violation found, matching what [Integrity.evaluate] returns. */
    val firstViolation: IntegrityViolationType? get() = violations.firstOrNull()
}
