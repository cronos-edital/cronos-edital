package com.cronosedital.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import com.cronosedital.app.ankidroid.AnkiDroidBridge
import com.cronosedital.app.documentos.DocumentosBridge
import com.cronosedital.app.focus.FocusNotificationManager
import com.cronosedital.app.focus.FocusSessionSnapshot
import com.cronosedital.app.focus.FocusSessionStore
import com.cronosedital.app.reminders.Reminder
import com.cronosedital.app.reminders.ReminderScheduler
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingPublishResult: MethodChannel.Result? = null
    private var pendingSnapshot: FocusSessionSnapshot? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private val ankiDroid by lazy { AnkiDroidBridge(this) }
    private val documentos by lazy { DocumentosBridge(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "publish" -> publish(call.arguments as? String, result)
                    "readSnapshot" -> result.success(FocusSessionStore(this).read()?.toJson())
                    "clear" -> {
                        FocusSessionStore(this).clear()
                        FocusNotificationManager(this).cancel()
                        result.success(null)
                    }
                    "openDigitalWellbeingSettings" -> {
                        openDigitalWellbeingSettings()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AnkiDroidBridge.CHANNEL)
            .setMethodCallHandler { call, result -> ankiDroid.handle(call, result) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DocumentosBridge.CHANNEL)
            .setMethodCallHandler { call, result -> documentos.handle(call, result) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, REMINDERS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "replaceAll" -> {
                        val raw = call.arguments as? String
                        if (raw == null) {
                            result.error("invalid_reminders", "Lista ausente", null)
                        } else {
                            try {
                                ReminderScheduler(this).replaceAll(Reminder.listFromJson(raw))
                                result.success(null)
                            } catch (error: org.json.JSONException) {
                                result.error("invalid_reminders", error.message, null)
                            }
                        }
                    }
                    "cancelAll" -> {
                        ReminderScheduler(this).cancelAll()
                        result.success(null)
                    }
                    "hasPermission" -> result.success(hasNotificationPermission())
                    "requestPermission" -> requestNotificationPermission(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasNotificationPermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (hasNotificationPermission()) {
            result.success(true)
            return
        }
        if (pendingPermissionResult != null) {
            result.error("permission_pending", "Permissão de notificação pendente", null)
            return
        }
        pendingPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQUEST_REMINDER_NOTIFICATIONS,
        )
    }

    private fun publish(raw: String?, result: MethodChannel.Result) {
        if (raw == null) {
            result.error("invalid_snapshot", "Snapshot ausente", null)
            return
        }
        val snapshot =
            try {
                FocusSessionSnapshot.fromJson(raw)
            } catch (error: IllegalArgumentException) {
                result.error("invalid_snapshot", error.message, null)
                return
            }

        FocusSessionStore(this).write(snapshot)
        if (
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                PackageManager.PERMISSION_GRANTED
        ) {
            if (pendingPublishResult != null) {
                result.error("permission_pending", "Permissão de notificação pendente", null)
                return
            }
            pendingPublishResult = result
            pendingSnapshot = snapshot
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTIFICATIONS)
            return
        }

        FocusNotificationManager(this).show(snapshot)
        result.success(null)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (documentos.onActivityResult(requestCode, resultCode, data)) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (ankiDroid.onPermissionResult(requestCode, grantResults)) return
        if (requestCode == REQUEST_REMINDER_NOTIFICATIONS) {
            val result = pendingPermissionResult
            pendingPermissionResult = null
            result?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            return
        }
        if (requestCode != REQUEST_NOTIFICATIONS) return

        val result = pendingPublishResult
        val snapshot = pendingSnapshot
        pendingPublishResult = null
        pendingSnapshot = null
        if (result == null || snapshot == null) return

        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            FocusNotificationManager(this).show(snapshot)
            result.success(null)
        } else {
            result.error(
                "notification_permission_denied",
                "Permissão de notificação negada",
                null,
            )
        }
    }

    private fun openDigitalWellbeingSettings() {
        val wellbeing = Intent("android.settings.WELLBEING_SETTINGS")
        val intent =
            if (wellbeing.resolveActivity(packageManager) != null) {
                wellbeing
            } else {
                Intent(Settings.ACTION_SETTINGS)
            }
        startActivity(intent)
    }

    companion object {
        private const val CHANNEL_NAME = "com.cronosedital.app/focus"
        private const val REQUEST_NOTIFICATIONS = 3305
        private const val REQUEST_REMINDER_NOTIFICATIONS = 3306
        private const val REMINDERS_CHANNEL = "com.cronosedital.app/reminders"
    }
}
