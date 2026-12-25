package com.ducna.mobilesecurity.privacy

/**
 * Behaviour of a privacy screen.
 *
 * @property blocksScreenCapture sets `WindowManager.LayoutParams.FLAG_SECURE`, which
 *   makes screenshots fail, blanks screen recordings and screen-sharing, and keeps
 *   the window out of the recents thumbnail. Defaults to `true`.
 * @property hidesInRecents hides the recents thumbnail without blocking capture.
 *   Only consulted when [blocksScreenCapture] is `false`, since `FLAG_SECURE`
 *   already covers recents. Requires API 33+.
 * @property onScreenshot called when the user takes a screenshot of this activity.
 *   Requires API 34+; on older releases Android gives apps no screenshot signal at
 *   all, so the callback simply never fires. The image itself is already blocked
 *   by [blocksScreenCapture] — this is for logging or warning.
 */
data class PrivacyScreenConfiguration(
    val blocksScreenCapture: Boolean = true,
    val hidesInRecents: Boolean = false,
    val onScreenshot: (() -> Unit)? = null
) {
    companion object {
        /** Capture blocking only. */
        @JvmField
        val DEFAULT = PrivacyScreenConfiguration()

        /** Capture blocking plus a screenshot callback. */
        @JvmStatic
        fun withScreenshotlistener(onScreenshot: () -> Unit) =
            PrivacyScreenConfiguration(onScreenshot = onScreenshot)
    }
}
