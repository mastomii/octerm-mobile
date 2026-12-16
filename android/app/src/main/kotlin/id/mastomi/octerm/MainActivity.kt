package id.mastomi.octerm

import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import io.flutter.embedding.android.FlutterFragmentActivity

/**
 * The window onto the app. It borrows the engine that [OctermApplication] keeps running, so
 * closing the window (back, or swiping it out of recent apps) leaves open sessions alive.
 */
class MainActivity : FlutterFragmentActivity() {
    override fun getCachedEngineId(): String = OctermApplication.ENGINE

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The engine is already running when a new window opens onto it, so the app is ready at
        // once: drop the system splash instead of animating it (its fade otherwise stays stuck
        // part-way and greys the screen).
        if (Build.VERSION.SDK_INT >= 31) splashScreen.setOnExitAnimationListener { it.remove() }
    }

    override fun onPostResume() {
        super.onPostResume()
        // Android 8+ greys a focused view over when the phone leaves touch mode (a key from a
        // hardware keyboard, a remote, adb). Flutter draws the whole app in one view, so the whole
        // app went grey; Flutter shows focus itself.
        if (Build.VERSION.SDK_INT >= 26) noFocusHighlight(window.decorView)
    }

    private fun noFocusHighlight(v: View) {
        if (Build.VERSION.SDK_INT < 26) return
        v.defaultFocusHighlightEnabled = false
        if (v is ViewGroup) for (i in 0 until v.childCount) noFocusHighlight(v.getChildAt(i))
    }
}
