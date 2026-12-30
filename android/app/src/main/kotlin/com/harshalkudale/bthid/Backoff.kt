package com.harshalkudale.bthid

/** Retry delays, kept free of Android types so they can be unit tested. */
object Backoff {
    /** Tries to get a dropped link back before waiting for the host or the user. */
    const val MAX_RECONNECTS = 7

    /** Wait before registration retry [n] (1-based): 0.5 s doubling to 30 s. Never gives up. */
    fun registerDelay(n: Int): Long = doubling(500L, n, 30_000L)

    /** Wait before reconnect [n] (1-based) after a lost link, or null once we stop trying. */
    fun reconnectDelay(n: Int): Long? = if (n > MAX_RECONNECTS) null else doubling(1_500L, n, 60_000L)

    private fun doubling(first: Long, n: Int, max: Long): Long =
        (first shl (n - 1).coerceIn(0, 16)).coerceAtMost(max)
}
