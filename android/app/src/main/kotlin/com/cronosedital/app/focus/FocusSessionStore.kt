package com.cronosedital.app.focus

import android.content.Context

class FocusSessionStore(context: Context) {
    private val preferences =
        context.getSharedPreferences(PREFERENCES_NAME, Context.MODE_PRIVATE)

    fun read(): FocusSessionSnapshot? {
        val raw = preferences.getString(SNAPSHOT_KEY, null) ?: return null
        return try {
            FocusSessionSnapshot.fromJson(raw)
        } catch (_: IllegalArgumentException) {
            clear()
            null
        }
    }

    fun write(snapshot: FocusSessionSnapshot) {
        check(preferences.edit().putString(SNAPSHOT_KEY, snapshot.toJson()).commit()) {
            "Não foi possível persistir sessão foco"
        }
    }

    fun clear() {
        preferences.edit().remove(SNAPSHOT_KEY).apply()
    }

    companion object {
        const val PREFERENCES_NAME = "cronos_focus_session"
        const val SNAPSHOT_KEY = "snapshot"
    }
}
