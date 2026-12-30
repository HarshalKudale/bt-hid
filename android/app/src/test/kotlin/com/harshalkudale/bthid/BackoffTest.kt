package com.harshalkudale.bthid

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class BackoffTest {
    @Test
    fun registrationRetriesGrowThenHoldAndNeverStop() {
        assertEquals(500L, Backoff.registerDelay(1))
        assertEquals(1000L, Backoff.registerDelay(2))
        assertEquals(30_000L, Backoff.registerDelay(8))
        assertEquals(30_000L, Backoff.registerDelay(100_000))
    }

    @Test
    fun reconnectsAreBounded() {
        assertEquals(1500L, Backoff.reconnectDelay(1))
        assertEquals(60_000L, Backoff.reconnectDelay(Backoff.MAX_RECONNECTS))
        assertNull(Backoff.reconnectDelay(Backoff.MAX_RECONNECTS + 1))
    }
}
