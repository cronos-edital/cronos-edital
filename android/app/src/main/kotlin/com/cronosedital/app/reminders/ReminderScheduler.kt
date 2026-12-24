package com.cronosedital.app.reminders

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent

/**
 * Agenda lembretes com AlarmManager em modo inexato
 * (`setAndAllowWhileIdle`): não exige SCHEDULE_EXACT_ALARM nem
 * USE_EXACT_ALARM, e o sistema pode atrasar alguns minutos para poupar
 * bateria — aceitável para lembretes de estudo.
 */
class ReminderScheduler(private val context: Context) {
    private val alarms = context.getSystemService(AlarmManager::class.java)
    private val store = ReminderStore(context)

    /** Substitui toda a agenda pelos lembretes informados. */
    fun replaceAll(reminders: List<Reminder>) {
        cancelStored()
        val now = System.currentTimeMillis()
        val future = reminders.filter { it.atMillis > now }.take(Reminder.MAX_REMINDERS)
        future.forEach { schedule(it) }
        store.write(future)
    }

    /** Reagenda o que está salvo (após boot/atualização do app). */
    fun restore() {
        val now = System.currentTimeMillis()
        val future = store.read().filter { it.atMillis > now }
        future.forEach { schedule(it) }
        store.write(future)
    }

    fun cancelAll() {
        cancelStored()
        store.write(emptyList())
    }

    private fun cancelStored() {
        store.read().forEach { alarms.cancel(pendingIntent(it.id, null)) }
    }

    private fun schedule(reminder: Reminder) {
        alarms.setAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP,
            reminder.atMillis,
            pendingIntent(reminder.id, reminder),
        )
    }

    private fun pendingIntent(id: Int, reminder: Reminder?): PendingIntent {
        val intent =
            Intent(context, ReminderReceiver::class.java).apply {
                action = ReminderReceiver.ACTION_FIRE
                putExtra(ReminderReceiver.EXTRA_ID, id)
                if (reminder != null) {
                    putExtra(ReminderReceiver.EXTRA_TITLE, reminder.title)
                    putExtra(ReminderReceiver.EXTRA_BODY, reminder.body)
                    putExtra(ReminderReceiver.EXTRA_KIND, reminder.kind)
                }
            }
        return PendingIntent.getBroadcast(
            context,
            REQUEST_BASE + id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    companion object {
        private const val REQUEST_BASE = 40000
    }
}
