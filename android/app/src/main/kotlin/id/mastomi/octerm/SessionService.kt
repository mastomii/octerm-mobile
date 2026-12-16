package id.mastomi.octerm

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * A foreground service that runs only while a terminal or SFTP connection is open. Without it,
 * Android cuts an app's network a few seconds after it leaves the screen, which drops every
 * SSH connection when the user switches apps.
 */
class SessionService : Service() {
    companion object {
        private const val CHANNEL = "connections"
        private const val ID = 1
        const val ACTION_QUIT = "id.mastomi.octerm.QUIT"
        @Volatile var running = false

        fun update(ctx: Context, count: Int, text: String) {
            if (count <= 0) {
                if (running) ctx.stopService(Intent(ctx, SessionService::class.java))
                return
            }
            if (running) {
                // Already in the foreground: just refresh the text (works from the background too).
                ctx.getSystemService(NotificationManager::class.java)?.notify(ID, build(ctx, text))
                return
            }
            val i = Intent(ctx, SessionService::class.java).putExtra("text", text)
            if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
        }

        private fun build(ctx: Context, text: String): Notification {
            val nm = ctx.getSystemService(NotificationManager::class.java)
            if (Build.VERSION.SDK_INT >= 26 && nm?.getNotificationChannel(CHANNEL) == null) {
                nm?.createNotificationChannel(NotificationChannel(CHANNEL, "Open connections", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "Shown while Octerm keeps SSH connections open"
                    setShowBadge(false)
                })
            }
            val launch = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)?.apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_NEW_TASK
            }
            val pi = PendingIntent.getActivity(ctx, 0, launch, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            @Suppress("DEPRECATION")
            val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(ctx, CHANNEL) else Notification.Builder(ctx)
            val quit = PendingIntent.getService(
                ctx, 1, Intent(ctx, SessionService::class.java).setAction(ACTION_QUIT),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            @Suppress("DEPRECATION")
            b.addAction(Notification.Action.Builder(0, "Quit Octerm", quit).build())
            return b.setSmallIcon(R.drawable.ic_stat_octerm)
                .setContentTitle("Octerm")
                .setContentText(text)
                .setContentIntent(pi)
                .setOngoing(true)
                .setShowWhen(false)
                .setCategory(Notification.CATEGORY_SERVICE)
                .build()
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_QUIT) {
            OctermApplication.requestQuit(applicationContext)
            return START_NOT_STICKY
        }
        val n = build(this, intent?.getStringExtra("text") ?: "Connected")
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(ID, n)
        }
        running = true
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // The window was swiped out of recent apps. The sessions live in the engine, which
        // outlives the window, so keep running: only Quit ends them.
    }

    override fun onDestroy() {
        running = false
        super.onDestroy()
    }
}
