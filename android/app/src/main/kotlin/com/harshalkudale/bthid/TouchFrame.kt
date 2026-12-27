package com.harshalkudale.bthid

/** Builds the multi-touch touchpad input report (ID 6) described in [HidDescriptor]. */
object TouchFrame {
    data class Contact(val id: Int, val tip: Boolean, val x: Int, val y: Int)

    fun build(contacts: List<Contact>, scanTime: Int, button: Boolean): ByteArray {
        val r = ByteArray(HidDescriptor.reportSizes.getValue(HidDescriptor.ID_TOUCHPAD))
        val n = minOf(contacts.size, HidDescriptor.TP_MAX_CONTACTS)
        for (i in 0 until n) {
            val c = contacts[i]
            val o = i * 6
            val x = c.x.coerceIn(0, HidDescriptor.TP_LOGICAL_MAX)
            val y = c.y.coerceIn(0, HidDescriptor.TP_LOGICAL_MAX)
            r[o] = (0x01 or (if (c.tip) 0x02 else 0)).toByte() // confidence, tip
            r[o + 1] = (c.id and 0x0F).toByte()
            r[o + 2] = (x and 0xFF).toByte()
            r[o + 3] = (x shr 8).toByte()
            r[o + 4] = (y and 0xFF).toByte()
            r[o + 5] = (y shr 8).toByte()
        }
        r[30] = (scanTime and 0xFF).toByte()
        r[31] = ((scanTime shr 8) and 0xFF).toByte()
        r[32] = n.toByte()
        r[33] = (if (button) 1 else 0).toByte()
        return r
    }
}
