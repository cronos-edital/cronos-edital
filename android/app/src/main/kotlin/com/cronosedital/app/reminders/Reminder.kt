package com.cronosedital.app.reminders

import org.json.JSONArray
import org.json.JSONObject

/** Um lembrete local agendado pelo app (issue #65). */
data class Reminder(
    val id: Int,
    val atMillis: Long,
    val title: String,
    val body: String,
    val kind: String,
) {
    fun toJson(): JSONObject =
        JSONObject()
            .put("id", id)
            .put("at", atMillis)
            .put("title", title)
            .put("body", body)
            .put("kind", kind)

    companion object {
        const val MAX_REMINDERS = 64
        private const val MAX_TEXT = 300

        /** Lê a lista enviada pelo Dart, descartando itens inválidos. */
        fun listFromJson(raw: String): List<Reminder> {
            val array = JSONArray(raw)
            val out = ArrayList<Reminder>()
            for (i in 0 until minOf(array.length(), MAX_REMINDERS)) {
                val o = array.optJSONObject(i) ?: continue
                val id = o.optInt("id", -1)
                val at = o.optLong("at", -1L)
                val title = o.optString("title", "").take(MAX_TEXT)
                if (id < 0 || at <= 0L || title.isBlank()) continue
                out.add(
                    Reminder(
                        id = id,
                        atMillis = at,
                        title = title,
                        body = o.optString("body", "").take(MAX_TEXT),
                        kind = o.optString("kind", "geral").take(40),
                    ),
                )
            }
            return out
        }

        fun listToJson(list: List<Reminder>): String {
            val array = JSONArray()
            list.forEach { array.put(it.toJson()) }
            return array.toString()
        }
    }
}
