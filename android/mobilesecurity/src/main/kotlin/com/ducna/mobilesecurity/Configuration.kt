package com.ducna.mobilesecurity

import android.content.Context
import com.ducna.mobilesecurity.integrity.IntegrityCheck
import com.ducna.mobilesecurity.integrity.IntegrityViolationType
import java.util.concurrent.atomic.AtomicReference

/** What [PrivacyApplication] does when a device fails its integrity check. */
sealed class ViolationPolicy {

    /**
     * Return the result and invoke [MobileSecurityConfiguration.onViolation],
     * leaving the decision to the host app. This is the default.
     */
    object Report : ViolationPolicy()

    /** Present a blocking dialog whose only action closes the app. */
    object Alert : ViolationPolicy()

    /** Finish every activity and kill the process immediately. */
    object Terminate : ViolationPolicy()
}

/** Copy and behaviour for the dialog shown by [ViolationPolicy.Alert]. */
data class AlertConfiguration(
    /** Dialog title. `null` uses the bundled localized string. */
    val title: String? = null,
    /** Title of the action that dismisses the dialog. `null` uses the bundled string. */
    val exitActionTitle: String? = null,
    /** Overrides the body text. Return `null` to keep the violation's own message. */
    val messageProvider: ((IntegrityViolationType) -> String?)? = null,
    /** Whether dismissing the dialog closes the app. */
    val terminatesOnDismiss: Boolean = true
) {
    internal fun title(context: Context): String =
        title ?: context.getString(R.string.mobilesecurity_alert_title)

    internal fun exitActionTitle(context: Context): String =
        exitActionTitle ?: context.getString(R.string.mobilesecurity_alert_exit)

    internal fun message(context: Context, violation: IntegrityViolationType): String =
        messageProvider?.invoke(violation) ?: violation.message(context)
}

/**
 * Library-wide settings.
 *
 * Set once, early in [android.app.Application.onCreate]:
 *
 * ```kotlin
 * MobileSecurity.configuration = MobileSecurityConfiguration(
 *     checks = if (BuildConfig.DEBUG) IntegrityCheck.DEVICE else IntegrityCheck.ALL,
 *     onViolation = { analytics.log("integrity_violation", it.name) }
 * )
 * ```
 */
data class MobileSecurityConfiguration(
    /** Which probes [PrivacyApplication.validateSecurity] runs. */
    val checks: Set<IntegrityCheck> = IntegrityCheck.ALL,

    /** What happens when a probe fails. */
    val violationPolicy: ViolationPolicy = ViolationPolicy.Report,

    /** Copy for [ViolationPolicy.Alert]. */
    val alert: AlertConfiguration = AlertConfiguration(),

    /** Installers accepted by [IntegrityCheck.SIDELOADED]. */
    val trustedInstallers: Set<String> = IntegrityCheck.DEFAULT_TRUSTED_INSTALLERS,

    /** Invoked on the main thread for every detected violation, whatever the policy. */
    val onViolation: ((IntegrityViolationType) -> Unit)? = null
)

/** The library's namespace and configuration entry point. */
object MobileSecurity {

    /** Semantic version of the library. */
    const val VERSION: String = "1.0.0"

    private val store = AtomicReference(MobileSecurityConfiguration())

    /** Library-wide settings. Safe to read and write from any thread. */
    @JvmStatic
    var configuration: MobileSecurityConfiguration
        get() = store.get()
        set(value) = store.set(value)
}
