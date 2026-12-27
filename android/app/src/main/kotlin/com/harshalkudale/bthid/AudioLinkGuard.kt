package com.harshalkudale.bthid

import android.bluetooth.BluetoothA2dp
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHeadset
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log

/**
 * Keeps the link to a host keyboard-and-mouse only.
 *
 * When the phone pairs with a computer that offers itself as a speaker (Linux
 * with PipeWire does), Android also connects its own media audio (A2DP, with
 * media controls) and call audio (HFP) to that computer. The phone's sound then
 * goes to the computer instead of your earbuds. This app never asks for those
 * links; Android's Bluetooth service makes them.
 *
 * What this does, all best effort and harmless if refused:
 *  - watches the public A2DP and headset profiles for an audio link to a host
 *    this app has used as a keyboard and mouse;
 *  - asks Android once to drop that link (older Android allows it; Android 13
 *    and later only let system apps do it, so the call is refused there);
 *  - if the link is still up a few seconds later, reports the host so the app
 *    can show a one-time tip to switch audio off for it in Bluetooth settings,
 *    which Android then remembers for that device.
 *
 * It never touches the HID registration, the report descriptor or the HID
 * connection, and never connects any audio itself.
 */
object AudioLinkGuard {
    private const val TAG = "BtHidAudio"
    private const val CHECK_AFTER_MS = 4_000L
    private const val RETRY_GAP_MS = 60_000L

    private var context: Context? = null
    private var a2dp: BluetoothProfile? = null
    private var headset: BluetoothProfile? = null
    private val main = Handler(Looper.getMainLooper())
    private val lastTry = HashMap<String, Long>()

    /** Address of a host that still has an audio link we couldn't drop, or null. */
    @Volatile var stuckHost: String? = null
        private set
    @Volatile private var stuckName: String? = null

    fun state(): Map<String, Any?> = mapOf(
        "audioLinkHost" to stuckHost,
        "audioLinkName" to stuckName,
    )

    /** Needs BLUETOOTH_CONNECT; called once the HID service runs. Safe to call again. */
    fun init(ctx: Context) {
        if (context != null) return
        val app = ctx.applicationContext
        context = app
        try {
            val adapter = app.getSystemService(BluetoothManager::class.java)?.adapter ?: return
            adapter.getProfileProxy(app, proxyListener, BluetoothProfile.A2DP)
            adapter.getProfileProxy(app, proxyListener, BluetoothProfile.HEADSET)
            val filter = IntentFilter().apply {
                addAction(BluetoothA2dp.ACTION_CONNECTION_STATE_CHANGED)
                addAction(BluetoothHeadset.ACTION_CONNECTION_STATE_CHANGED)
            }
            if (Build.VERSION.SDK_INT >= 33) {
                app.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
            } else {
                app.registerReceiver(receiver, filter)
            }
            HidController.listeners.add(hidListener)
        } catch (e: Exception) {
            Log.w(TAG, "audio guard not started", e)
        }
    }

    private val proxyListener = object : BluetoothProfile.ServiceListener {
        override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
            if (profile == BluetoothProfile.A2DP) a2dp = proxy
            if (profile == BluetoothProfile.HEADSET) headset = proxy
            main.post { checkCurrentHost() }
        }

        override fun onServiceDisconnected(profile: Int) {
            if (profile == BluetoothProfile.A2DP) a2dp = null
            if (profile == BluetoothProfile.HEADSET) headset = null
        }
    }

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, intent: Intent) {
            val device = deviceExtra(intent) ?: return
            val state = intent.getIntExtra(BluetoothProfile.EXTRA_STATE, -1)
            if (state == BluetoothProfile.STATE_CONNECTED && isOurHost(device.address)) {
                handleAudioLink(device)
            } else if (state == BluetoothProfile.STATE_DISCONNECTED && device.address == stuckHost) {
                // Maybe switched off in settings: re-check both profiles.
                main.postDelayed({ recheck(device) }, 500)
            }
        }
    }

    // When the HID link comes up, look for an audio link to the same host.
    private var lastHidHost: String? = null
    private val hidListener: () -> Unit = { main.post { checkCurrentHost() } }

    private fun checkCurrentHost() {
        val addr = currentHidHost()
        if (addr == lastHidHost) return
        lastHidHost = addr
        if (addr == null) return
        val device = bondedDevice(addr) ?: return
        if (hasAudioLink(device)) handleAudioLink(device)
    }

    private fun currentHidHost(): String? =
        try { HidController.state()["connected"] as? String } catch (e: Exception) { null }

    /** A host this app is connected to now, or has connected to as a keyboard and mouse before. */
    private fun isOurHost(address: String): Boolean {
        if (address == currentHidHost()) return true
        return try {
            @Suppress("UNCHECKED_CAST")
            val hosts = HidController.state()["hosts"] as? List<Map<String, Any?>> ?: return false
            hosts.any { it["address"] == address && it["used"] == true }
        } catch (e: Exception) {
            false
        }
    }

    private fun handleAudioLink(device: BluetoothDevice) {
        val now = SystemClock.uptimeMillis()
        val last = lastTry[device.address] ?: 0L
        if (now - last < RETRY_GAP_MS && last != 0L) return
        lastTry[device.address] = now
        tryDisconnect(a2dp, device)
        tryDisconnect(headset, device)
        main.postDelayed({ recheck(device) }, CHECK_AFTER_MS)
    }

    private fun recheck(device: BluetoothDevice) {
        val still = hasAudioLink(device)
        val changed = if (still) {
            val c = stuckHost != device.address
            stuckHost = device.address
            stuckName = try { device.name } catch (e: SecurityException) { null } ?: device.address
            c
        } else if (stuckHost == device.address) {
            stuckHost = null
            stuckName = null
            true
        } else {
            false
        }
        if (changed) for (l in HidController.listeners.toList()) runCatching { l() }
    }

    fun hasAudioLink(device: BluetoothDevice): Boolean =
        connected(a2dp, device) || connected(headset, device)

    private fun connected(p: BluetoothProfile?, device: BluetoothDevice): Boolean = try {
        p?.getConnectionState(device) == BluetoothProfile.STATE_CONNECTED
    } catch (e: Exception) {
        false
    }

    /**
     * Asks the profile to drop its link to [device]. This is a hidden method; on
     * Android 13+ the Bluetooth service refuses it for ordinary apps, which is
     * caught here and only means the user gets the one-time tip instead.
     */
    private fun tryDisconnect(p: BluetoothProfile?, device: BluetoothDevice) {
        if (p == null || !connected(p, device)) return
        try {
            val m = p.javaClass.getMethod("disconnect", BluetoothDevice::class.java)
            val ok = m.invoke(p, device)
            Log.i(TAG, "asked ${p.javaClass.simpleName} to drop ${device.address}: $ok")
        } catch (e: Throwable) {
            Log.i(TAG, "${p.javaClass.simpleName} won't drop audio for ${device.address}: ${e.cause ?: e}")
        }
    }

    private fun bondedDevice(address: String): BluetoothDevice? = try {
        context?.getSystemService(BluetoothManager::class.java)?.adapter?.getRemoteDevice(address)
    } catch (e: Exception) {
        null
    }

    private fun deviceExtra(intent: Intent): BluetoothDevice? =
        if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
        }
}
