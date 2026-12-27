package com.harshalkudale.bthid

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TextToolsTest {
    @Test
    fun planTypesAsciiAndCountsTheRest() {
        val p = TextTyper.plan("Hi é\r\n")
        // H (shift), i, space, newline; é skipped; \r dropped quietly.
        assertEquals(4, p.strokes.size)
        assertEquals(1, p.skipped)
        assertEquals(KeyMap.Stroke(KeyMap.MOD_LSHIFT, 0x0B), p.strokes[0])
        assertEquals(KeyMap.Stroke(0, 0x28), p.strokes[3])
    }

    @Test
    fun planCoversAUrl() {
        val url = "https://example.com/a?b=1&c=%20#top"
        val p = TextTyper.plan(url)
        assertEquals(0, p.skipped)
        assertEquals(url.length, p.strokes.size)
    }

    @Test
    fun keepAwakeIntervalsSnapToOffered() {
        assertEquals(30, KeepAwake.normalizeInterval(1))
        assertEquals(60, KeepAwake.normalizeInterval(70))
        assertEquals(240, KeepAwake.normalizeInterval(10_000))
    }

    @Test
    fun keepAwakeOnlyNudgesWhenOnConnectedAndIdle() {
        assertTrue(KeepAwake.due(true, true, now = 61_000, last = 1_000, seconds = 60))
        assertFalse(KeepAwake.due(true, true, now = 30_000, last = 1_000, seconds = 60))
        assertFalse(KeepAwake.due(true, false, now = 99_000, last = 1_000, seconds = 60))
        assertFalse(KeepAwake.due(false, true, now = 99_000, last = 1_000, seconds = 60))
    }
}
