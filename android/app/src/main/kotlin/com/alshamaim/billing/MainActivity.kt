package com.alshamaim.billing

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app/updater").setMethodCallHandler { call, result ->
            when (call.method) {
                // Whether Android lets this app install APKs ("Install unknown apps").
                "canInstall" -> result.success(
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()
                )
                // Whether the next update can install with no prompt at all.
                "canInstallSilently" -> result.success(UpdateInstaller.canInstallSilently(this))
                "openInstallSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startActivity(
                            Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                    }
                    result.success(null)
                }
                "install" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("bad_args", "path missing", null)
                    } else {
                        try {
                            // The person tapped Update: open the app again once Android has installed it.
                            getSharedPreferences("updater", MODE_PRIVATE).edit()
                                .putBoolean("reopen_after_update", true)
                                .putString("update_version", call.argument<String>("version") ?: "")
                                .apply()
                            UpdateInstaller.install(this, path)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("install_failed", e.message, null)
                        }
                    }
                }
                "shareWhatsApp" -> {
                    val ok = WhatsAppShare.share(
                        this,
                        call.argument<String>("path") ?: "",
                        call.argument<String>("phone") ?: "",
                        call.argument<String>("message") ?: "",
                    )
                    result.success(ok)
                }
                else -> result.notImplemented()
            }
        }
    }
}
