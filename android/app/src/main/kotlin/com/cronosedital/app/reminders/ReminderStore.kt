package com.cronosedital.app.reminders

import android.content.Context

/** Persiste a agenda de lembretes para reagendar após reinício. */
class ReminderStore(context: Context) {
    private val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun read(): List<Reminder> {
        val raw = prefs.getString(KEY, null) ?: return emptyList()
        return try {
            Reminder.listFromJson(raw)
        } catch (error: org.json.JSONException) {
            emptyList()
        }
    }

    fun write(list: List<Reminder>) {
        prefs.edit().putString(KEY, Reminder.listToJson(list)).apply()
    }

    fun remove(id: Int) {
        write(read().filterNot { it.id == id })
    }

    companion object {
        private const val PREFS = "cronos_reminders"
        private const val KEY = "scheduled"
    }
}
