package com.ducna.mobilesecurity.privacy

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.Application
import android.app.Dialog
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.view.Window
import android.view.WindowManager
import androidx.annotation.MainThread
import androidx.annotation.RequiresApi
import java.util.WeakHashMap
import java.util.concurrent.Executor

/**
 * Hides app content from screenshots, screen recordings and the recents overview.
 *
 * Protect one screen:
 *
 * ```kotlin
 * override fun onCreate(savedInstanceState: Bundle?) {
 *     super.onCreate(savedInstanceState)
 *     PrivacyScreen.enableSecurity(this)
 * }
 * ```
 *
 * Or the whole app, from `Application.onCreate`:
 *
 * ```kotlin
 * PrivacyScreen.enableSecurityForAllActivities(this)
 * ```
 *
 * Unlike the iOS counterpart this cannot protect a single view: `FLAG_SECURE` is a
 * window-level flag. Put sensitive content in its own activity or dialog to scope
 * the protection.
 *
 * All methods must be called on the main thread.
 */
object PrivacyScreen {

    private val protectedWindows = WeakHashMap<Window, PrivacyScreenConfiguration>()
    private val screenshotCallbacks = WeakHashMap<Activity, Any>()
    private var lifecycleCallbacks: Application.ActivityLifecycleCallbacks? = null

    /** Protects an activity's window and registers its screenshot callback. */
    @JvmStatic
    @JvmOverloads
    @MainThread
    fun enableSecurity(
        activity: Activity,
        configuration: PrivacyScreenConfiguration = PrivacyScreenConfiguration.DEFAULT
    ) {
        apply(activity.window, configuration)
        applyRecentsPolicy(activity, configuration)
        registerScreenshotCallback(activity, configuration)
    }

    /** Protects a dialog's own window, which does not inherit the activity's flag. */
    @JvmStatic
    @JvmOverloads
    @MainThread
    fun enableSecurity(
        dialog: Dialog,
        configuration: PrivacyScreenConfiguration = PrivacyScreenConfiguration.DEFAULT
    ) {
        dialog.window?.let { apply(it, configuration) }
    }

    /** Protects any window directly. */
    @JvmStatic
    @JvmOverloads
    @MainThread
    fun enableSecurity(
        window: Window,
        configuration: PrivacyScreenConfiguration = PrivacyScreenConfiguration.DEFAULT
    ) {
        apply(window, configuration)
    }

    /**
     * Protects every activity for the lifetime of the process, including ones
     * created later.
     *
     * The flag is set in `onActivityPreCreated` where available, so it lands
     * before the window is first drawn.
     */
    @JvmStatic
    @JvmOverloads
    @MainThread
    fun enableSecurityForAllActivities(
        application: Application,
        configuration: PrivacyScreenConfiguration = PrivacyScreenConfiguration.DEFAULT
    ) {
        if (lifecycleCallbacks != null) return

        val callbacks = object : Application.ActivityLifecycleCallbacks {
            override fun onActivityPreCreated(activity: Activity, savedInstanceState: Bundle?) {
                enableSecurity(activity, configuration)
            }

            override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {
                // Covers API levels where `onActivityPreCreated` is not delivered.
                enableSecurity(activity, configuration)
            }

            override fun onActivityStarted(activity: Activity) = Unit
            override fun onActivityResumed(activity: Activity) = Unit
            override fun onActivityPaused(activity: Activity) = Unit
            override fun onActivityStopped(activity: Activity) = Unit
            override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit

            override fun onActivityDestroyed(activity: Activity) {
                unregisterScreenshotCallback(activity)
            }
        }

        application.registerActivityLifecycleCallbacks(callbacks)
        lifecycleCallbacks = callbacks
    }

    /** Stops protecting newly created activities. Already-protected windows keep their flag. */
    @JvmStatic
    @MainThread
    fun disableSecurityForAllActivities(application: Application) {
        lifecycleCallbacks?.let(application::unregisterActivityLifecycleCallbacks)
        lifecycleCallbacks = null
    }

    /** Removes the protection from an activity. */
    @JvmStatic
    @MainThread
    fun disableSecurity(activity: Activity) {
        clear(activity.window)
        unregisterScreenshotCallback(activity)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            runCatching { activity.setRecentsScreenshotEnabled(true) }
        }
    }

    /** Removes the protection from a dialog. */
    @JvmStatic
    @MainThread
    fun disableSecurity(dialog: Dialog) {
        dialog.window?.let(::clear)
    }

    /** Removes the protection from a window. */
    @JvmStatic
    @MainThread
    fun disableSecurity(window: Window) {
        clear(window)
    }

    /** Whether this window is currently protected. */
    @JvmStatic
    fun isEnabled(window: Window): Boolean =
        window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE != 0

    // region Internals

    private fun apply(window: Window, configuration: PrivacyScreenConfiguration) {
        if (configuration.blocksScreenCapture) {
            window.setFlags(
                WindowManager.LayoutParams.FLAG_SECURE,
                WindowManager.LayoutParams.FLAG_SECURE
            )
            protectedWindows[window] = configuration
        } else {
            clear(window)
        }
    }

    private fun clear(window: Window) {
        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        protectedWindows.remove(window)
    }

    private fun applyRecentsPolicy(activity: Activity, configuration: PrivacyScreenConfiguration) {
        // FLAG_SECURE already keeps the window out of recents; this is only for
        // callers who want the thumbnail hidden without blocking capture.
        if (configuration.blocksScreenCapture || !configuration.hidesInRecents) return
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        runCatching { activity.setRecentsScreenshotEnabled(false) }
    }

    private fun registerScreenshotCallback(
        activity: Activity,
        configuration: PrivacyScreenConfiguration
    ) {
        val listener = configuration.onScreenshot ?: return
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return
        if (screenshotCallbacks.containsKey(activity)) return
        if (!hasScreenCapturePermission(activity)) return
        registerScreenCaptureCallback(activity, listener)
    }

    /**
     * Whether the host app declared `DETECT_SCREEN_CAPTURE`.
     *
     * The library deliberately does not declare the permission itself: it would
     * then be merged into every consumer, including the majority that never pass
     * an `onScreenshot` listener. Apps that want the callback opt in by adding
     *
     * ```xml
     * <uses-permission android:name="android.permission.DETECT_SCREEN_CAPTURE" />
     * ```
     *
     * to their own manifest. Without it, `registerScreenCaptureCallback` throws
     * `SecurityException`, so the call is skipped rather than attempted.
     */
    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun hasScreenCapturePermission(activity: Activity): Boolean =
        activity.checkSelfPermission(Manifest.permission.DETECT_SCREEN_CAPTURE) ==
            PackageManager.PERMISSION_GRANTED

    // Lint cannot see through `hasScreenCapturePermission`, which is checked by
    // the only caller immediately before this runs.
    @SuppressLint("MissingPermission")
    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun registerScreenCaptureCallback(activity: Activity, listener: () -> Unit) {
        val executor = Executor { it.run() }
        val callback = Activity.ScreenCaptureCallback { listener() }
        runCatching {
            activity.registerScreenCaptureCallback(executor, callback)
            screenshotCallbacks[activity] = callback
        }
    }

    @SuppressLint("MissingPermission")
    private fun unregisterScreenshotCallback(activity: Activity) {
        val callback = screenshotCallbacks.remove(activity) ?: return
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return
        runCatching {
            activity.unregisterScreenCaptureCallback(callback as Activity.ScreenCaptureCallback)
        }
    }

    // endregion
}
