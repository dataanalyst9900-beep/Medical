package com.alshamaim.billing

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** After a background update, reopen the app so the accountant finds it ready. */
class UpdatedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        val prefs = context.getSharedPreferences("updater", Context.MODE_PRIVATE)
        if (!prefs.getBoolean("reopen_after_update", false)) return
        prefs.edit().putBoolean("reopen_after_update", false).apply()
        context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
            it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            try { context.startActivity(it) } catch (_: Exception) { }
        }
    }
}
