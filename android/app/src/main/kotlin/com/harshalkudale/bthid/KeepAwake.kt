package com.harshalkudale.bthid

import android.content.Context
import android.os.PowerManager
import android.os.SystemClock

/**
 * Keeps the connected device from going to sleep by sending a tiny bit of input
 * when nothing else has been sent for a while.
 *
 * It only uses the existing mouse and keyboard reports ([HidController.mouseMove]
 * and [HidController.key]), so the Bluetooth profile is unchanged. Runs on the
 * HID thread, so it keeps working with the app in the background while the
 * foreground service is up. A partial wake lock is held only while it is on and
 * a device is connected, so the phone's own sleep doesn't pause it.
 */
object KeepAwake {
    private const val PREFS = "bthid_keep_awake"
    private const val TICK_MS = 5_000L
    private const val SHIFT = 0xE1

    const val METHOD_MOUSE = "mouse"
    const val METHOD_KEY = "key"

    /** Intervals the UI offers, in seconds. */
    val intervals = listOf(30, 60, 120, 240)

    private var context: Context? = null
    private val token = Any()
    private var ticking = false
    private var wakeLock: PowerManager.WakeLock? = null

    @Volatile var enabled = false
        private set
    @Volatile var intervalSec = 60
        private set
    @Volatile var method = METHOD_MOUSE
        private set

    /** Last time the user sent input from the app (or this sent a nudge). */
    @Volatile private var lastInput = 0L
    @Volatile var nudges = 0
        private set

    /** Loads saved settings and resumes if it was on. Safe to call more than once. */
    fun init(ctx: Context) {
        if (context != null) return
        val app = ctx.applicationContext
        context = app
        val p = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        enabled = p.getBoolean("enabled", false)
        intervalSec = normalizeInterval(p.getInt("interval", 60))
        method = if (p.getString("method", METHOD_MOUSE) == METHOD_KEY) METHOD_KEY else METHOD_MOUSE
        if (enabled) startTicking()
    }

    fun normalizeInterval(sec: Int): Int = intervals.minByOrNull { kotlin.math.abs(it - sec) } ?: 60

    fun configure(on: Boolean, seconds: Int, how: String) {
        enabled = on
        intervalSec = normalizeInterval(seconds)
        method = if (how == METHOD_KEY) METHOD_KEY else METHOD_MOUSE
        context?.getSharedPreferences(PREFS, Context.MODE_PRIVATE)?.edit()
            ?.putBoolean("enabled", enabled)
            ?.putInt("interval", intervalSec)
            ?.putString("method", method)
            ?.apply()
        if (enabled) startTicking() else stopTicking()
        for (l in HidController.listeners.toList()) runCatching { l() }
    }

    /** Called for every input the user sends, so a nudge only goes out when idle. */
    fun noteInput() {
        lastInput = SystemClock.uptimeMillis()
    }

    fun state(): Map<String, Any?> = mapOf(
        "keepAwake" to enabled,
        "keepAwakeInterval" to intervalSec,
        "keepAwakeMethod" to method,
        "keepAwakeNudges" to nudges,
    )

    /** True when a nudge is due: on, connected, and idle for a whole interval. */
    fun due(on: Boolean, connected: Boolean, now: Long, last: Long, seconds: Int): Boolean =
        on && connected && now - last >= seconds * 1000L

    private fun startTicking() {
        if (ticking) return
        ticking = true
        lastInput = SystemClock.uptimeMillis()
        HidController.handler.postDelayed(tick, token, TICK_MS)
    }

    private fun stopTicking() {
        ticking = false
        HidController.handler.removeCallbacksAndMessages(token)
        holdWakeLock(false)
    }

    private val tick: Runnable = object : Runnable {
        override fun run() {
            if (!ticking) return
            val connected = HidController.connectedName() != null
            holdWakeLock(enabled && connected)
            val now = SystemClock.uptimeMillis()
            if (due(enabled, connected, now, lastInput, intervalSec)) {
                nudge()
                lastInput = now
            }
            HidController.handler.postDelayed(this, token, TICK_MS)
        }
    }

    private fun nudge() {
        val h = HidController.handler
        if (method == METHOD_KEY) {
            // A lone Shift tap types nothing and wakes or holds every common OS.
            HidController.key(SHIFT, true)
            h.postDelayed({ HidController.key(SHIFT, false) }, token, 40)
        } else {
            // One step right and back: the pointer ends where it was.
            HidController.mouseMove(1.0, 0.0)
            h.postDelayed({ HidController.mouseMove(-1.0, 0.0) }, token, 40)
        }
        nudges++
    }

    private fun holdWakeLock(hold: Boolean) {
        val ctx = context ?: return
        try {
            if (hold) {
                val wl = wakeLock ?: ctx.getSystemService(PowerManager::class.java)
                    ?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "bthid:keepawake")
                    ?.also { it.setReferenceCounted(false); wakeLock = it }
                if (wl != null && !wl.isHeld) wl.acquire()
            } else {
                wakeLock?.let { if (it.isHeld) it.release() }
            }
        } catch (e: Exception) {
            // Missing permission or a vendor quirk: keep awake still works while the phone is awake.
        }
    }
}
