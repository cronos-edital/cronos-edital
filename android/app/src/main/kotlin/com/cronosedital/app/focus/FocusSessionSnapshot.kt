package com.cronosedital.app.focus

import java.time.Instant
import org.json.JSONObject

enum class FocusSessionState(val wireName: String) {
    RUNNING("executando"),
    PAUSED("pausada"),
    FINISHED_PENDING("encerradaPendente");

    companion object {
        fun fromWireName(value: String): FocusSessionState =
            entries.firstOrNull { it.wireName == value }
                ?: throw IllegalArgumentException("Estado de sessão foco inválido: $value")
    }
}

data class FocusSessionSnapshot(
    val schemaVersion: Int = SCHEMA_VERSION,
    val id: String,
    val concursoId: String,
    val concursoNome: String,
    val materiaId: String,
    val materiaNome: String,
    val topicoId: String? = null,
    val state: FocusSessionState,
    val startedAt: Instant,
    val accumulatedSeconds: Long,
    val resumedAt: Instant?,
    val updatedAt: Instant,
    val transitionOrigin: String,
    val focusModeEnabled: Boolean,
    val historyRecorded: Boolean,
) {
    init {
        require(schemaVersion == SCHEMA_VERSION) { "Versão de sessão foco incompatível" }
        require(id.isNotBlank()) { "id vazio" }
        require(concursoId.isNotBlank()) { "concursoId vazio" }
        require(materiaId.isNotBlank()) { "materiaId vazio" }
        require(accumulatedSeconds >= 0) { "Duração negativa" }
        require(state != FocusSessionState.RUNNING || resumedAt != null) {
            "Sessão em execução exige resumedAt"
        }
    }

    fun durationAt(now: Instant): Long {
        if (state != FocusSessionState.RUNNING || resumedAt == null) return accumulatedSeconds
        val elapsed = now.epochSecond - resumedAt.epochSecond
        return accumulatedSeconds + elapsed.coerceAtLeast(0)
    }

    fun pause(now: Instant): FocusSessionSnapshot {
        if (state != FocusSessionState.RUNNING) return this
        return copy(
            state = FocusSessionState.PAUSED,
            accumulatedSeconds = durationAt(now),
            resumedAt = null,
            updatedAt = now,
            transitionOrigin = ANDROID_ORIGIN,
        )
    }

    fun resume(now: Instant): FocusSessionSnapshot {
        if (state != FocusSessionState.PAUSED) return this
        return copy(
            state = FocusSessionState.RUNNING,
            resumedAt = now,
            updatedAt = now,
            transitionOrigin = ANDROID_ORIGIN,
        )
    }

    fun finish(now: Instant): FocusSessionSnapshot {
        if (state == FocusSessionState.FINISHED_PENDING) return this
        return copy(
            state = FocusSessionState.FINISHED_PENDING,
            accumulatedSeconds = durationAt(now),
            resumedAt = null,
            updatedAt = now,
            transitionOrigin = ANDROID_ORIGIN,
        )
    }

    fun toJson(): String =
        JSONObject()
            .put("schemaVersion", schemaVersion)
            .put("id", id)
            .put("concursoId", concursoId)
            .put("concursoNome", concursoNome)
            .put("materiaId", materiaId)
            .put("materiaNome", materiaNome)
            .apply { if (topicoId != null) put("topicoId", topicoId) }
            .put("estado", state.wireName)
            .put("iniciadoEm", startedAt.toString())
            .put("duracaoAcumuladaSegundos", accumulatedSeconds)
            .apply { if (resumedAt != null) put("retomadoEm", resumedAt.toString()) }
            .put("updatedAt", updatedAt.toString())
            .put("origemUltimaTransicao", transitionOrigin)
            .put("modoFocoAtivo", focusModeEnabled)
            .put("historicoRegistrado", historyRecorded)
            .toString()

    companion object {
        const val SCHEMA_VERSION = 1
        private const val ANDROID_ORIGIN = "android"

        fun fromJson(raw: String): FocusSessionSnapshot {
            try {
                val json = JSONObject(raw)
                val schemaVersion = json.getInt("schemaVersion")
                require(schemaVersion == SCHEMA_VERSION) {
                    "Versão de sessão foco incompatível: $schemaVersion"
                }
                return FocusSessionSnapshot(
                    schemaVersion = schemaVersion,
                    id = json.requiredString("id"),
                    concursoId = json.requiredString("concursoId"),
                    concursoNome = json.requiredString("concursoNome"),
                    materiaId = json.requiredString("materiaId"),
                    materiaNome = json.requiredString("materiaNome"),
                    topicoId = json.optionalString("topicoId"),
                    state = FocusSessionState.fromWireName(json.requiredString("estado")),
                    startedAt = Instant.parse(json.requiredString("iniciadoEm")),
                    accumulatedSeconds = json.getLong("duracaoAcumuladaSegundos"),
                    resumedAt = json.optionalString("retomadoEm")?.let(Instant::parse),
                    updatedAt = Instant.parse(json.requiredString("updatedAt")),
                    transitionOrigin = json.requiredString("origemUltimaTransicao"),
                    focusModeEnabled = json.getBoolean("modoFocoAtivo"),
                    historyRecorded = json.getBoolean("historicoRegistrado"),
                )
            } catch (error: Exception) {
                if (error is IllegalArgumentException) throw error
                throw IllegalArgumentException("Snapshot de sessão foco inválido", error)
            }
        }

        private fun JSONObject.requiredString(key: String): String =
            getString(key).also { require(it.isNotBlank()) { "$key vazio" } }

        private fun JSONObject.optionalString(key: String): String? =
            if (!has(key) || isNull(key)) null else requiredString(key)
    }
}
