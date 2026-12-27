package com.harshalkudale.bthid

/**
 * Maps characters to HID keyboard usages for a US QWERTY host layout.
 * The host decides what a key code means, so a host set to another layout
 * will type different characters for some symbols.
 */
object KeyMap {
    const val MOD_LCTRL = 0x01
    const val MOD_LSHIFT = 0x02
    const val MOD_LALT = 0x04
    const val MOD_LGUI = 0x08

    data class Stroke(val modifiers: Int, val usage: Int)

    private val plain = HashMap<Char, Int>()
    private val shifted = HashMap<Char, Int>()

    init {
        for (i in 0 until 26) {
            plain['a' + i] = 0x04 + i
            shifted['A' + i] = 0x04 + i
        }
        val digits = "1234567890"
        val digitShift = "!@#$%^&*()"
        for (i in digits.indices) {
            plain[digits[i]] = 0x1E + i
            shifted[digitShift[i]] = 0x1E + i
        }
        plain['\n'] = 0x28
        plain['\t'] = 0x2B
        plain[' '] = 0x2C
        val sym = "-=[]\\;'`,./"
        val symShift = "_+{}|:\"~<>?"
        val symUsage = intArrayOf(0x2D, 0x2E, 0x2F, 0x30, 0x31, 0x33, 0x34, 0x35, 0x36, 0x37, 0x38)
        for (i in sym.indices) {
            plain[sym[i]] = symUsage[i]
            shifted[symShift[i]] = symUsage[i]
        }
    }

    fun stroke(c: Char): Stroke? {
        plain[c]?.let { return Stroke(0, it) }
        shifted[c]?.let { return Stroke(MOD_LSHIFT, it) }
        return null
    }
}
