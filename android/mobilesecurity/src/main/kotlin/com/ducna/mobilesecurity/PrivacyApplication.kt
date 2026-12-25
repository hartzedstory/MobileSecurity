package com.ducna.mobilesecurity

import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.Process
import com.ducna.mobilesecurity.integrity.Integrity
import com.ducna.mobilesecurity.integrity.IntegrityCheck
import com.ducna.mobilesecurity.integrity.IntegrityReport
import com.ducna.mobilesecurity.integrity.IntegrityViolation
import com.ducna.mobilesecurity.integrity.IntegrityViolationType
import kotlin.system.exitProcess

/**
 * Device-integrity enforcement for the whole application.
 *
 * ```kotlin
 * class App : Application() {
 *     override fun onCreate() {
 *         super.onCreate()
 *         MobileSecurity.configuration = MobileSecurity.configuration.copy(
 *             checks = if (BuildConfig.DEBUG) IntegrityCheck.DEVICE else IntegrityCheck.ALL
 *         )
 *     }
 * }
 *
 * class MainActivity : AppCompatActivity() {
 *     override fun onCreate(savedInstanceState: Bundle?) {
 *         super.onCreate(savedInstanceState)
 *         val result = PrivacyApplication.validateSecurity(this)
 *         if (!result.isSecure) showBlockedScreen(result.violationType)
 *     }
 * }
 * ```
 */
object PrivacyApplication {

    private val mainHandler = Handler(Looper.getMainLooper())

    /**
     * Runs the configured integrity probes and applies
     * [MobileSecurityConfiguration.violationPolicy].
     *
     * Stops at the first failing probe; call [audit] to see every failure.
     *
     * Touches the filesystem, so prefer a background thread when calling it from
     * a latency-sensitive path. Policy side effects are always posted to the main
     * thread.
     *
     * @param checks overrides [MobileSecurityConfiguration.checks] for this call only.
     */
    @JvmStatic
    @JvmOverloads
    fun validateSecurity(
        context: Context,
        checks: Set<IntegrityCheck>? = null
    ): IntegrityViolation {
        val configuration = MobileSecurity.configuration
        val result = Integrity(configuration.trustedInstallers)
            .evaluate(context, checks ?: configuration.checks)

        result.violationType?.let { handle(context, it, configuration) }
        return result
    }

    /**
     * Runs every configured probe and reports all failures without applying any
     * policy. Nothing is shown and nothing is terminated.
     */
    @JvmStatic
    @JvmOverloads
    fun audit(context: Context, checks: Set<IntegrityCheck>? = null): IntegrityReport {
        val configuration = MobileSecurity.configuration
        return Integrity(configuration.trustedInstallers)
            .audit(context, checks ?: configuration.checks)
    }

    /** Whether the process is running on an emulator. */
    @JvmStatic
    val isEmulator: Boolean get() = Integrity().isEmulator()

    private fun handle(
        context: Context,
        violation: IntegrityViolationType,
        configuration: MobileSecurityConfiguration
    ) {
        onMainThread {
            configuration.onViolation?.invoke(violation)

            when (configuration.violationPolicy) {
                ViolationPolicy.Report -> Unit
                ViolationPolicy.Alert -> presentAlert(context, violation, configuration)
                ViolationPolicy.Terminate -> terminate(context)
            }
        }
    }

    /**
     * Shows the blocking dialog.
     *
     * Needs an [Activity] context: a dialog cannot be attached to an application
     * context. With any other context the policy degrades to
     * [ViolationPolicy.Report] rather than crashing the host app.
     */
    private fun presentAlert(
        context: Context,
        violation: IntegrityViolationType,
        configuration: MobileSecurityConfiguration
    ) {
        val activity = context as? Activity ?: return
        if (activity.isFinishing || activity.isDestroyed) return

        val alert = configuration.alert
        AlertDialog.Builder(activity)
            .setTitle(alert.title(activity))
            .setMessage(alert.message(activity, violation))
            .setCancelable(false)
            .setPositiveButton(alert.exitActionTitle(activity)) { dialog, _ ->
                dialog.dismiss()
                if (alert.terminatesOnDismiss) terminate(activity)
            }
            .show()
    }

    /** Finishes the task and kills the process. */
    private fun terminate(context: Context) {
        (context as? Activity)?.finishAffinity()
        Process.killProcess(Process.myPid())
        exitProcess(0)
    }

    private fun onMainThread(body: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) body() else mainHandler.post(body)
    }
}
