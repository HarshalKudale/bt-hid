package com.harshalkudale.bthid

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class HidDescriptorTest {
    /** Walks the descriptor items and sums input bits per report ID. */
    private fun inputBytesPerReport(desc: ByteArray): Map<Int, Int> {
        var i = 0
        var size = 0
        var count = 0
        var id = 0
        var depth = 0
        val bits = HashMap<Int, Int>()
        while (i < desc.size) {
            val prefix = desc[i].toInt() and 0xFF
            val len = when (prefix and 3) { 3 -> 4; else -> prefix and 3 }
            var v = 0
            for (k in 0 until len) v = v or ((desc[i + 1 + k].toInt() and 0xFF) shl (8 * k))
            i += 1 + len
            when (prefix and 0xFC) {
                0x74 -> size = v
                0x94 -> count = v
                0x84 -> id = v
                0xA0 -> depth++
                0xC0 -> depth--
                0x80 -> bits[id] = (bits[id] ?: 0) + size * count
            }
        }
        assertEquals("collections balanced", 0, depth)
        return bits.mapValues { it.value / 8 }
    }

    @Test
    fun reportSizesMatchDescriptor() {
        assertEquals(HidDescriptor.reportSizes, inputBytesPerReport(HidDescriptor.bytes))
    }

    @Test
    fun keyMapCoversAscii() {
        for (c in ' '..'~') assertNotNull("missing $c", KeyMap.stroke(c))
        assertEquals(KeyMap.Stroke(KeyMap.MOD_LSHIFT, 0x04), KeyMap.stroke('A'))
        assertEquals(KeyMap.Stroke(0, 0x28), KeyMap.stroke('\n'))
        assertNull(KeyMap.stroke('é'))
    }
}
