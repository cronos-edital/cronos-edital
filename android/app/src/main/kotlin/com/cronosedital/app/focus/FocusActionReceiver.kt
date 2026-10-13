package com.cronosedital.app.focus

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import java.time.Instant

class FocusActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val store = FocusSessionStore(context)
        val current = store.read() ?: return
        val now = Instant.now()
        val updated =
            when (intent.action) {
                ACTION_PAUSE -> current.pause(now)
                ACTION_RESUME -> current.resume(now)
                ACTION_FINISH -> current.finish(now)
                else -> return
            }
        if (updated === current) return

        store.write(updated)
        val notifications = FocusNotificationManager(context)
        if (updated.state == FocusSessionState.FINISHED_PENDING) {
            notifications.cancel()
        } else {
            notifications.show(updated)
        }
    }

    companion object {
        const val ACTION_PAUSE = "com.cronosedital.app.FOCUS_PAUSE"
        const val ACTION_RESUME = "com.cronosedital.app.FOCUS_RESUME"
        const val ACTION_FINISH = "com.cronosedital.app.FOCUS_FINISH"
    }
}
