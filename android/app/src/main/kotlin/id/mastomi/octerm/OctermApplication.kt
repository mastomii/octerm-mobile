package id.mastomi.octerm

import android.app.ActivityManager
import android.app.Application
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.Process
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.install.model.UpdateAvailability
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Runs the Flutter engine for the life of the process, not of the screen. Swiping Octerm out of
 * recent apps only closes its window: the engine, and with it every open terminal and file
 * connection, keeps running (the foreground service keeps the process alive). Opening the app
 * again shows the same sessions. Only "Quit" (in the app or on the notification) ends them.
 */
class OctermApplication : Application() {
    companion object {
        const val ENGINE = "main"
        const val CHANNEL = "octerm/background"
        var channel: MethodChannel? = null

        /** Asks the app to close its sessions and quit; quits anyway if it does not answer. */
        fun requestQuit(ctx: Context) {
            val ch = channel
            val done = Runnable { exit(ctx) }
            val h = Handler(Looper.getMainLooper())
            h.postDelayed(done, 3000)
            if (ch == null) return
            ch.invokeMethod("quit", null, object : MethodChannel.Result {
                override fun success(result: Any?) {}
                override fun error(code: String, msg: String?, details: Any?) {}
                override fun notImplemented() {}
            })
        }

        /** Ends everything: the service, the window and the process. */
        fun exit(ctx: Context) {
            try {
                ctx.stopService(Intent(ctx, SessionService::class.java))
                ctx.getSystemService(ActivityManager::class.java)?.appTasks?.forEach { it.finishAndRemoveTask() }
            } catch (_: Exception) {
            }
            Handler(Looper.getMainLooper()).postDelayed({ Process.killProcess(Process.myPid()) }, 300)
        }
    }

    override fun onCreate() {
        super.onCreate()
        val engine = FlutterEngine(this)
        val loader = FlutterInjector.instance().flutterLoader()
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "main")
        )
        FlutterEngineCache.getInstance().put(ENGINE, engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "octerm/updates").setMethodCallHandler { call, result ->
            when (call.method) {
                "check" -> {
                    try {
                        AppUpdateManagerFactory.create(this).appUpdateInfo.addOnCompleteListener { task ->
                            val info = if (task.isSuccessful) task.result else null
                            result.success(info?.takeIf {
                                it.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE
                            }?.availableVersionCode())
                        }
                    } catch (_: Exception) {
                        result.success(null) // Google Play is optional.
                    }
                }
                "open" -> result.success(openPlayStore())
                else -> result.notImplemented()
            }
        }
        val ch = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    val count = call.argument<Int>("count") ?: 0
                    val text = call.argument<String>("text") ?: ""
                    try {
                        SessionService.update(applicationContext, count, text)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("fgs", e.message, null)
                    }
                }
                "sdk" -> result.success(android.os.Build.VERSION.SDK_INT)
                "exit" -> {
                    result.success(true)
                    exit(applicationContext)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun openPlayStore(): Boolean {
        val url = Uri.parse("https://play.google.com/store/apps/details?id=$packageName")
        for (target in listOf("com.android.vending", null)) {
            try {
                startActivity(Intent(Intent.ACTION_VIEW, url).setPackage(target).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: Exception) {
                // Fall back to the browser if the Play Store app is unavailable.
            }
        }
        return false
    }
}
