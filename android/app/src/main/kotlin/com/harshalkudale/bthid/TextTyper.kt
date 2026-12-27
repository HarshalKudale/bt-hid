package com.harshalkudale.bthid

import android.os.SystemClock

/**
 * Types longer text (snippets, voice typing) at a chosen pace and can be stopped
 * part way through.
 *
 * It only uses [HidController.key], the same keyboard report the Keyboard tab
 * sends, so nothing about the Bluetooth profile changes. Shift goes down in its
 * own report before the key and comes up after it, which hosts that drop fast
 * key changes (TVs, remote desktops) handle better than both at once.
 */
object TextTyper {
    private const val SHIFT = 0xE1
    private val token = Any()

    /** Fastest pace: about 40 characters a second, the same as the Keyboard tab. */
    const val MIN_INTERVAL_MS = 24

    /** Slowest pace allowed from the UI. */
    const val MAX_INTERVAL_MS = 250

    private var until = 0L
    @Volatile var busyUntil = 0L
        private set

    // What this typer currently holds down on the host, so a stop can let go.
    private var heldUsage = 0
    private var heldShift = false

    data class Plan(val strokes: List<KeyMap.Stroke>, val skipped: Int)

    /** Turns text into key strokes; characters the US layout can't type are counted and dropped. */
    fun plan(text: String): Plan {
        val strokes = ArrayList<KeyMap.Stroke>(text.length)
        var skipped = 0
        for (c in text) {
            if (c == '\r') continue
            val s = KeyMap.stroke(c)
            if (s == null) skipped++ else strokes.add(s)
        }
        return Plan(strokes, skipped)
    }

    /**
     * Queues [text] to be typed one character every [intervalMs]. Returns the
     * number of skipped characters and how long the typing will take from now.
     */
    fun type(text: String, intervalMs: Int): Map<String, Int> {
        val p = plan(text)
        val step = intervalMs.coerceIn(MIN_INTERVAL_MS, MAX_INTERVAL_MS).toLong()
        val half = step / 2
        val h = HidController.handler
        val now = SystemClock.uptimeMillis()
        var t = maxOf(now, until)
        for (s in p.strokes) {
            val shift = s.modifiers and KeyMap.MOD_LSHIFT != 0
            val usage = s.usage
            h.postAtTime({
                if (shift) { heldShift = true; HidController.key(SHIFT, true) }
                heldUsage = usage
                HidController.key(usage, true)
            }, token, t)
            h.postAtTime({
                HidController.key(usage, false)
                heldUsage = 0
                if (shift) { HidController.key(SHIFT, false); heldShift = false }
            }, token, t + half)
            t += step
        }
        until = t
        busyUntil = t
        return mapOf("skipped" to p.skipped, "ms" to (t - now).toInt().coerceAtLeast(0))
    }

    /** Drops whatever is still queued and lets go of any key this typer holds. */
    fun stop() {
        val h = HidController.handler
        h.removeCallbacksAndMessages(token)
        until = 0L
        busyUntil = 0L
        h.post {
            if (heldUsage != 0) { HidController.key(heldUsage, false); heldUsage = 0 }
            if (heldShift) { HidController.key(SHIFT, false); heldShift = false }
        }
    }
}
