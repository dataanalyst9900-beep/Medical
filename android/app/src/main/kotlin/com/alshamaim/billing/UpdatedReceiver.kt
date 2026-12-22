package com.alshamaim.billing

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * After an update the person asked for, open the app again on the new version.
 * Some Android versions don't let an app open itself from the background, so a
 * notification "Updated · tap to open" is shown as well.
 */
class UpdatedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        val prefs = context.getSharedPreferences("updater", Context.MODE_PRIVATE)
        if (!prefs.getBoolean("reopen_after_update", false)) return
        val version = prefs.getString("update_version", "") ?: ""
        prefs.edit().putBoolean("reopen_after_update", false).apply()
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return
        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        try { context.startActivity(launch) } catch (_: Exception) { }
        notifyUpdated(context, launch, version)
    }

    private fun notifyUpdated(context: Context, launch: Intent, version: String) {
        try {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channelId = "app_updates"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                nm.createNotificationChannel(
                    NotificationChannel(channelId, "App updates", NotificationManager.IMPORTANCE_HIGH)
                )
            }
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) flags = flags or PendingIntent.FLAG_IMMUTABLE
            val open = PendingIntent.getActivity(context, 7001, launch, flags)
            @Suppress("DEPRECATION")
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, channelId)
            } else {
                Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
            }
            val text = if (version.isNotEmpty()) "Updated to version $version. Tap to open." else "Updated. Tap to open."
            val n = builder
                .setSmallIcon(context.resources.getIdentifier("ic_stat_bill", "drawable", context.packageName))
                .setContentTitle("Al-Shamaim is up to date")
                .setContentText(text)
                .setContentIntent(open)
                .setAutoCancel(true)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) n.setTimeoutAfter(10 * 60 * 1000L)
            nm.notify(7001, n.build())
        } catch (_: Exception) { }
    }
}
