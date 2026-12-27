package com.harshalkudale.bthid

import org.junit.Assert.assertEquals
import org.junit.Test
import java.security.MessageDigest

/**
 * Hosts cache the report descriptor when they pair, so any change to it forces
 * re-pairing everywhere and can stop a host from accepting the phone at all.
 * This pins the bytes shipped in v0.1.0. If this test fails, the change needs a
 * new descriptor version and testing on every host before it is merged.
 */
class UnchangedProfileTest {
    @Test
    fun descriptorIsTheV010Descriptor() {
        val hex = MessageDigest.getInstance("SHA-256").digest(HidDescriptor.bytes)
            .joinToString("") { "%02x".format(it) }
        assertEquals(293, HidDescriptor.bytes.size)
        assertEquals("0c3d47e0609dbe153d35f3fa2de61660b513d3507b329dd4a178d9c4de71a867", hex)
        assertEquals(1, HidDescriptor.VERSION)
    }

    @Test
    fun reportIdsAreUnchanged() {
        assertEquals(1, HidDescriptor.ID_KEYBOARD)
        assertEquals(2, HidDescriptor.ID_MOUSE)
        assertEquals(3, HidDescriptor.ID_CONSUMER)
        assertEquals(4, HidDescriptor.ID_SYSTEM)
        assertEquals(5, HidDescriptor.ID_GAMEPAD)
    }
}
