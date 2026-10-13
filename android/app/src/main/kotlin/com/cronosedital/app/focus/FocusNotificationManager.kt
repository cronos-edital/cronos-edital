package com.cronosedital.app.focus

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import com.cronosedital.app.MainActivity
import java.time.Instant
import java.util.Locale

class FocusNotificationManager(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    fun show(snapshot: FocusSessionSnapshot) {
        if (snapshot.state == FocusSessionState.FINISHED_PENDING) {
            cancel()
            return
        }
        createChannel()

        val builder =
            notificationBuilder()
                .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                .setContentTitle("Sessão de estudo")
                .setContentText(snapshot.materiaNome)
                .setCategory(Notification.CATEGORY_STOPWATCH)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setContentIntent(openAppIntent())
                .addAction(toggleAction(snapshot))
                .addAction(
                    Notification.Action.Builder(
                        null,
                        "Encerrar",
                        actionIntent(FocusActionReceiver.ACTION_FINISH, REQUEST_FINISH),
                    ).build(),
                )
                .addAction(Notification.Action.Builder(null, "Abrir", openAppIntent()).build())

        if (snapshot.state == FocusSessionState.RUNNING) {
            val durationMillis = snapshot.durationAt(Instant.now()) * 1000L
            builder
                .setWhen(System.currentTimeMillis() - durationMillis)
                .setUsesChronometer(true)
                .setShowWhen(true)
        } else {
            builder
                .setSubText(formatDuration(snapshot.accumulatedSeconds))
                .setUsesChronometer(false)
                .setShowWhen(false)
        }

        manager.notify(NOTIFICATION_ID, builder.build())
    }

    fun cancel() {
        manager.cancel(NOTIFICATION_ID)
    }

    private fun notificationBuilder(): Notification.Builder =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel =
            NotificationChannel(
                CHANNEL_ID,
                "Sessão de estudo",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Controles da sessão de estudo ativa"
                setShowBadge(false)
            }
        manager.createNotificationChannel(channel)
    }

    private fun toggleAction(snapshot: FocusSessionSnapshot): Notification.Action {
        val paused = snapshot.state == FocusSessionState.PAUSED
        val action =
            if (paused) FocusActionReceiver.ACTION_RESUME else FocusActionReceiver.ACTION_PAUSE
        val requestCode = if (paused) REQUEST_RESUME else REQUEST_PAUSE
        val title = if (paused) "Retomar" else "Pausar"
        val icon = if (paused) android.R.drawable.ic_media_play else android.R.drawable.ic_media_pause
        return Notification.Action.Builder(icon, title, actionIntent(action, requestCode)).build()
    }

    private fun actionIntent(action: String, requestCode: Int): PendingIntent {
        val intent = Intent(context, FocusActionReceiver::class.java).setAction(action)
        return PendingIntent.getBroadcast(context, requestCode, intent, pendingIntentFlags())
    }

    private fun openAppIntent(): PendingIntent {
        val intent =
            Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
        return PendingIntent.getActivity(context, REQUEST_OPEN, intent, pendingIntentFlags())
    }

    private fun pendingIntentFlags(): Int =
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

    private fun formatDuration(seconds: Long): String {
        val hours = seconds / 3600
        val minutes = (seconds % 3600) / 60
        val remaining = seconds % 60
        return String.format(Locale.getDefault(), "%02d:%02d:%02d", hours, minutes, remaining)
    }

    companion object {
        const val CHANNEL_ID = "focus_session"
        const val NOTIFICATION_ID = 3301
        private const val REQUEST_OPEN = 3300
        private const val REQUEST_PAUSE = 3302
        private const val REQUEST_RESUME = 3303
        private const val REQUEST_FINISH = 3304
    }
}
