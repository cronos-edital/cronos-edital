package com.cronosedital.app.focus

import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Test

class FocusSessionSnapshotTest {
    private val start = Instant.parse("2026-10-13T12:00:00Z")

    private fun running(): FocusSessionSnapshot =
        FocusSessionSnapshot(
            id = "foco-1",
            concursoId = "c1",
            concursoNome = "Receita",
            materiaId = "m1",
            materiaNome = "Português",
            topicoId = "t1",
            state = FocusSessionState.RUNNING,
            startedAt = start,
            accumulatedSeconds = 120,
            resumedAt = start.plusSeconds(120),
            updatedAt = start.plusSeconds(120),
            transitionOrigin = "flutter",
            focusModeEnabled = true,
            historyRecorded = false,
        )

    @Test
    fun `round trip preserves every field`() {
        val snapshot = running()

        assertEquals(snapshot, FocusSessionSnapshot.fromJson(snapshot.toJson()))
    }

    @Test
    fun `unknown schema version is rejected`() {
        val invalid = running().toJson().replace("\"schemaVersion\":1", "\"schemaVersion\":2")

        assertThrows(IllegalArgumentException::class.java) {
            FocusSessionSnapshot.fromJson(invalid)
        }
    }

    @Test
    fun `pause resume and finish preserve accumulated duration`() {
        val pauseAt = start.plusSeconds(300)
        val resumeAt = start.plusSeconds(600)
        val finishAt = start.plusSeconds(720)

        val paused = running().pause(pauseAt)
        assertEquals(FocusSessionState.PAUSED, paused.state)
        assertEquals(300, paused.accumulatedSeconds)
        assertEquals(null, paused.resumedAt)

        val resumed = paused.resume(resumeAt)
        assertEquals(FocusSessionState.RUNNING, resumed.state)
        assertEquals(resumeAt, resumed.resumedAt)

        val finished = resumed.finish(finishAt)
        assertEquals(FocusSessionState.FINISHED_PENDING, finished.state)
        assertEquals(420, finished.accumulatedSeconds)
        assertEquals(null, finished.resumedAt)
    }

    @Test
    fun `repeated transitions are idempotent`() {
        val now = start.plusSeconds(300)
        val active = running()
        val paused = active.pause(now)
        val finished = paused.finish(now)

        assertSame(paused, paused.pause(now))
        assertSame(active, active.resume(now))
        assertSame(finished, finished.finish(now))
        assertSame(finished, finished.pause(now))
        assertSame(finished, finished.resume(now))
    }

    @Test
    fun `clock moving backwards never lowers accumulated duration`() {
        val snapshot = running()
        val beforeResume = start.plusSeconds(60)

        assertEquals(120, snapshot.durationAt(beforeResume))
        assertEquals(120, snapshot.pause(beforeResume).accumulatedSeconds)
    }
}
