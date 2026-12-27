package com.harshalkudale.bthid

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class HidDescriptorTest {
    /** Walks the descriptor items and sums bits per report ID for one main item tag. */
    private fun bytesPerReport(desc: ByteArray, mainTag: Int): Map<Int, Int> {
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
                mainTag -> bits[id] = (bits[id] ?: 0) + size * count
            }
        }
        assertEquals("collections balanced", 0, depth)
        return bits.mapValues { it.value / 8 }
    }

    @Test
    fun reportSizesMatchDescriptor() {
        assertEquals(HidDescriptor.reportSizes, bytesPerReport(HidDescriptor.bytes, 0x80))
    }

    @Test
    fun featureSizesMatchDescriptor() {
        assertEquals(HidDescriptor.featureSizes, bytesPerReport(HidDescriptor.bytes, 0xB0))
        assertEquals(256, HidDescriptor.certificationBlob.size)
        assertEquals(0xFC.toByte(), HidDescriptor.certificationBlob[0])
    }

    @Test
    fun touchFrameLayout() {
        val r = TouchFrame.build(
            listOf(TouchFrame.Contact(id = 2, tip = true, x = 1500, y = 300)),
            scanTime = 0x1234,
            button = true,
        )
        assertEquals(34, r.size)
        assertEquals(0x03, r[0].toInt()) // confidence + tip
        assertEquals(2, r[1].toInt())
        assertEquals(1500, (r[2].toInt() and 0xFF) or ((r[3].toInt() and 0xFF) shl 8))
        assertEquals(300, (r[4].toInt() and 0xFF) or ((r[5].toInt() and 0xFF) shl 8))
        assertEquals(0x34, r[30].toInt() and 0xFF)
        assertEquals(0x12, r[31].toInt() and 0xFF)
        assertEquals(1, r[32].toInt()) // contact count
        assertEquals(1, r[33].toInt()) // button
    }

    @Test
    fun keyMapCoversAscii() {
        for (c in ' '..'~') assertNotNull("missing $c", KeyMap.stroke(c))
        assertEquals(KeyMap.Stroke(KeyMap.MOD_LSHIFT, 0x04), KeyMap.stroke('A'))
        assertEquals(KeyMap.Stroke(0, 0x28), KeyMap.stroke('\n'))
        assertNull(KeyMap.stroke('é'))
    }
}
