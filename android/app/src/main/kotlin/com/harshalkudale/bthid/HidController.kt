package com.harshalkudale.bthid

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppQosSettings
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import java.util.concurrent.CopyOnWriteArraySet
import java.util.concurrent.Executor

/**
 * Owns the Bluetooth HID Device profile for the whole app.
 *
 * Android allows one HID registration per phone and one connected host at a time,
 * so this is a process-wide singleton. The foreground [HidService] keeps the
 * process alive; the Flutter UI talks to this object through [MainActivity].
 *
 * Every Bluetooth call runs on one background thread ([handler]), so report
 * order is preserved and the UI thread never blocks.
 */
@SuppressLint("MissingPermission")
object HidController {
    private const val TAG = "BtHid"
    private const val PREFS = "bthid"
    private const val KEY_USED = "used_hosts"
    private const val KEY_LAST = "last_host"
    private const val KEY_AUTO = "auto_reconnect"
    private const val KEY_SENDS_LEDS = "hosts_sending_leds"
    private const val PREFS_SEEN = "bthid_last_connected"
    private const val MAX_CONNECT_ATTEMPTS = 4
    private const val REGISTER_TIMEOUT_MS = 5_000L
    private const val CONNECT_TIMEOUT_MS = 10_000L
    private const val SWITCH_TIMEOUT_MS = 4_000L
    private const val HOST_BACK_DELAY_MS = 2_500L

    /**
     * How long a new link must last before it counts. A host that has lost its copy of our HID
     * record (BlueZ rescans services while the app is closed, say) accepts both channels and
     * drops them some 30 ms later, which is a refusal, not a connection.
     */
    private const val SETTLE_MS = 1_000L

    /**
     * When to check that the host really has a keyboard. Hosts that send the Caps Lock state do so
     * within 0.1 s; the rest of the time lets a host that connected to us re-read our services.
     */
    private const val SILENCE_CHECK_MS = 5_000L

    private lateinit var appContext: Context
    private var initialized = false

    private val thread = HandlerThread("bthid").apply { start() }
    internal val handler = Handler(thread.looper)
    private val executor = Executor { handler.post(it) }
    private val main = Handler(Looper.getMainLooper())

    private var hid: BluetoothHidDevice? = null

    /**
     * We hold a proxy request. Android re-delivers the proxy by itself after Bluetooth restarts;
     * asking again would deliver it twice and make us register against ourselves.
     */
    private var proxyRequested = false

    /** null = still checking, false = this phone's ROM has no HID Device profile. */
    @Volatile var profileAvailable: Boolean? = null
        private set
    @Volatile var registered = false
        private set
    @Volatile private var connected: BluetoothDevice? = null
    @Volatile private var connecting: BluetoothDevice? = null
    @Volatile private var pending: BluetoothDevice? = null
    @Volatile private var lastError: String? = null
    @Volatile private var leds = 0
    @Volatile var wantRegistered = false
        private set
    @Volatile private var pairingMode = false
    @Volatile private var discovering = false
    private val found = LinkedHashMap<String, BluetoothDevice>()
    private var registerAttempts = 0

    // Connection attempts the user asked for. Hosts (BlueZ especially) often refuse the
    // first try right after pairing while they are still reading the phone's services,
    // so a refused attempt is retried a few times before we call it failed.
    @Volatile private var target: BluetoothDevice? = null
    private var attempt = 0
    @Volatile private var failedHost: String? = null
    @Volatile private var lastPaired: String? = null

    /** registerApp was accepted and its onAppStatusChanged has not arrived yet. */
    private var registering = false

    /** We asked the stack to connect and it has not answered yet. */
    private var awaitingConnect = false

    /** The user pressed Disconnect, so don't bring the link back until they ask. */
    private var userDisconnected = false
    private var reconnects = 0

    /**
     * BlueZ without a valid copy of our HID record can also keep the link open with no input device
     * behind it: both sides say connected and nothing works. The tell is that the host never sends
     * the keyboard LED state. Only trusted for hosts that have sent it before (or just refused us),
     * because some hosts never do.
     */
    private var refusedBy: String? = null
    private var heardFromHost = false
    private var reopened = false

    /** The current link has lasted [SETTLE_MS]; only then do we call it connected. */
    @Volatile private var settled = false

    // Every timer is a single named task, so a newer one always replaces the older one.
    private val registerRetry = Runnable { if (wantRegistered && !registered && !registering) register() }
    private val registerTimeout = Runnable { onRegisterTimeout() }
    private val connectTimeout = Runnable { onConnectTimeout() }
    private val connectRetry = Runnable { onConnectRetry() }
    private val switchTimeout = Runnable { onSwitchTimeout() }
    private val reconnect = Runnable { reconnectNow() }
    private val settle = Runnable { onSettled() }
    private val silenceCheck = Runnable { onSilenceCheck() }

    /** Called (on any thread) whenever something the UI shows has changed. */
    val listeners = CopyOnWriteArraySet<() -> Unit>()

    private val adapter: BluetoothAdapter?
        get() = appContext.getSystemService(BluetoothManager::class.java)?.adapter

    // ---------------------------------------------------------------- setup

    fun init(context: Context) {
        if (initialized) return
        initialized = true
        appContext = context.applicationContext
        val filter = IntentFilter().apply {
            addAction(BluetoothAdapter.ACTION_STATE_CHANGED)
            addAction(BluetoothDevice.ACTION_BOND_STATE_CHANGED)
            addAction(BluetoothDevice.ACTION_ACL_CONNECTED)
            addAction(BluetoothDevice.ACTION_FOUND)
            addAction(BluetoothDevice.ACTION_NAME_CHANGED)
            addAction(BluetoothAdapter.ACTION_DISCOVERY_STARTED)
            addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
            addAction(BluetoothAdapter.ACTION_SCAN_MODE_CHANGED)
        }
        if (Build.VERSION.SDK_INT >= 33) {
            appContext.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            appContext.registerReceiver(receiver, filter)
        }
    }

    /** Get the profile proxy and register our HID app. Needs BLUETOOTH_CONNECT. */
    fun start() = handler.post {
        wantRegistered = true
        val a = adapter
        if (a == null) {
            profileAvailable = false
            lastError = "This phone has no Bluetooth adapter."
            notifyChanged(); return@post
        }
        if (!a.isEnabled) {
            lastError = null
            notifyChanged(); return@post
        }
        if (hid != null) {
            // Opening the app again is a fresh chance for both the registration and the link.
            registerAttempts = 0
            reconnects = 0
            if (!registered) register() else if (idle()) reconnectNow()
            return@post
        }
        if (proxyRequested) return@post
        val ok = try {
            a.getProfileProxy(appContext, profileListener, BluetoothProfile.HID_DEVICE)
        } catch (e: SecurityException) {
            lastError = "Bluetooth permission is missing."
            false
        }
        if (!ok) {
            profileAvailable = false
            lastError = lastError ?: "This phone does not offer the Bluetooth HID Device profile."
            notifyChanged()
            return@post
        }
        proxyRequested = true
        // Some ROMs accept the call but never answer. Give it a few seconds.
        handler.postDelayed({
            if (hid == null && profileAvailable == null) {
                proxyRequested = false
                profileAvailable = false
                lastError = "The Bluetooth HID Device profile did not respond on this phone."
                notifyChanged()
            }
        }, 5000)
    }

    /** Disconnect and remove the SDP record. Only for an explicit stop. */
    fun stop() = handler.post {
        wantRegistered = false
        clearLinkState(keepConnected = true)
        handler.removeCallbacks(registerRetry)
        handler.removeCallbacks(registerTimeout)
        registering = false
        registerAttempts = 0
        userDisconnected = false
        pending = null
        releaseAllInternal()
        connected?.let { d -> runCatching { hid?.disconnect(d) } }
        runCatching { hid?.unregisterApp() }
        registered = false
        hid?.let { p -> runCatching { adapter?.closeProfileProxy(BluetoothProfile.HID_DEVICE, p) } }
        hid = null
        proxyRequested = false
        profileAvailable = null
        connected = null
        connecting = null
        notifyChanged()
    }

    private val profileListener = object : BluetoothProfile.ServiceListener {
        override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
            handler.post {
                if (profile != BluetoothProfile.HID_DEVICE) return@post
                hid = proxy as BluetoothHidDevice
                profileAvailable = true
                Log.i(TAG, "HID Device proxy connected")
                if (wantRegistered) register()
                notifyChanged()
            }
        }

        override fun onServiceDisconnected(profile: Int) {
            handler.post {
                if (profile != BluetoothProfile.HID_DEVICE) return@post
                Log.w(TAG, "HID Device proxy lost")
                hid = null
                registering = false
                registered = false
                clearLinkState()
                notifyChanged()
            }
        }
    }

    private fun register() {
        val p = hid ?: return
        // A second registerApp while the first is pending is refused as "already registered".
        if (registered || registering) return
        handler.removeCallbacks(registerRetry)
        val sdp = BluetoothHidDeviceAppSdpSettings(
            "BT HID",
            "Phone as keyboard, mouse, gamepad and remote",
            "bt-hid",
            BluetoothHidDevice.SUBCLASS1_COMBO,
            HidDescriptor.bytes,
        )
        // Low-latency QoS, as in Google's WearMouse sample.
        val qos = BluetoothHidDeviceAppQosSettings(
            BluetoothHidDeviceAppQosSettings.SERVICE_BEST_EFFORT,
            800, 9, 0, 11250, BluetoothHidDeviceAppQosSettings.MAX,
        )
        val ok = try {
            p.registerApp(sdp, null, qos, executor, callback)
        } catch (e: SecurityException) {
            lastError = "Bluetooth permission is missing."
            false
        }
        Log.i(TAG, "registerApp -> $ok")
        if (ok) {
            registering = true
            lastError = null
            handler.removeCallbacks(registerTimeout)
            handler.postDelayed(registerTimeout, REGISTER_TIMEOUT_MS)
        } else {
            // Android records us as the owner before the stack accepts the registration, and keeps
            // that record when the stack refuses (it is still tearing down the previous one, say).
            // From then on every retry fails as "another app is registered". Let go of our own
            // claim first; this does nothing when a different app really holds the profile.
            runCatching { p.unregisterApp() }
            // The first refusals are normally that teardown, so don't alarm the user yet.
            if (registerAttempts >= 3 && lastError == null) {
                lastError = "Could not register as a HID device. Another app may be using it. Close other keyboard, mouse or gamepad apps; this app keeps trying."
            }
            scheduleReRegister()
        }
        notifyChanged()
    }

    private fun onRegisterTimeout() {
        if (!registering || registered) return
        Log.w(TAG, "registration was accepted but never confirmed")
        registering = false
        runCatching { hid?.unregisterApp() }
        scheduleReRegister()
    }

    private fun scheduleReRegister() {
        if (!wantRegistered) return
        registerAttempts++
        handler.removeCallbacks(registerRetry)
        handler.postDelayed(registerRetry, Backoff.registerDelay(registerAttempts))
    }

    /** Forget the link and every timer that belongs to it. */
    private fun clearLinkState(keepConnected: Boolean = false) {
        handler.removeCallbacks(connectTimeout)
        handler.removeCallbacks(connectRetry)
        handler.removeCallbacks(switchTimeout)
        handler.removeCallbacks(reconnect)
        handler.removeCallbacks(settle)
        handler.removeCallbacks(silenceCheck)
        awaitingConnect = false
        target = null
        attempt = 0
        if (!keepConnected) {
            settled = false
            connected = null
            connecting = null
        }
    }

    private fun idle() = connected == null && connecting == null && pending == null && target == null

    private val callback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(pluggedDevice: BluetoothDevice?, isRegistered: Boolean) {
            Log.i(TAG, "onAppStatusChanged registered=$isRegistered plugged=${pluggedDevice?.address}")
            handler.removeCallbacks(registerTimeout)
            registering = false
            // A late answer after stop() must not bring the state back.
            registered = isRegistered && wantRegistered
            if (registered) {
                handler.removeCallbacks(registerRetry)
                lastError = null
                val next = pending
                if (next != null) {
                    pending = null
                    target = next
                    connectInternal(next)
                } else if (idle()) {
                    reconnects = 0
                    reconnectNow()
                }
            } else {
                clearLinkState()
                resetReportState()
                scheduleReRegister()
            }
            notifyChanged()
        }

        override fun onConnectionStateChanged(device: BluetoothDevice, state: Int) {
            Log.i(TAG, "onConnectionStateChanged ${device.address} state=$state")
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> onConnected(device)
                BluetoothProfile.STATE_CONNECTING -> connecting = device
                BluetoothProfile.STATE_DISCONNECTED -> onDisconnected(device)
            }
            notifyChanged()
        }

        override fun onGetReport(device: BluetoothDevice, type: Byte, id: Byte, bufferSize: Int) {
            val size = HidDescriptor.reportSizes[id.toInt()]
            val p = hid ?: return
            if (type == BluetoothHidDevice.REPORT_TYPE_INPUT && size != null) {
                // A gamepad at rest is not all zeros: hat 0 means "up".
                val data = if (id.toInt() == HidDescriptor.ID_GAMEPAD) pad.copyOf() else ByteArray(size)
                p.replyReport(device, type, id, data)
            } else {
                p.reportError(device, BluetoothHidDevice.ERROR_RSP_INVALID_RPT_ID)
            }
        }

        override fun onSetReport(device: BluetoothDevice, type: Byte, id: Byte, data: ByteArray) {
            if (type == BluetoothHidDevice.REPORT_TYPE_OUTPUT && id.toInt() == HidDescriptor.ID_KEYBOARD && data.isNotEmpty()) {
                onHostLeds(data.last().toInt() and 0xFF)
            }
            hid?.reportError(device, BluetoothHidDevice.ERROR_RSP_SUCCESS)
        }

        override fun onSetProtocol(device: BluetoothDevice, protocol: Byte) {
            Log.i(TAG, "onSetProtocol $protocol")
        }

        override fun onInterruptData(device: BluetoothDevice, reportId: Byte, data: ByteArray) {
            if (reportId.toInt() == HidDescriptor.ID_KEYBOARD && data.isNotEmpty()) {
                onHostLeds(data.last().toInt() and 0xFF)
            }
        }

        override fun onVirtualCableUnplug(device: BluetoothDevice) {
            Log.i(TAG, "virtual cable unplug ${device.address}")
            if (connected?.address == device.address) {
                clearLinkState()
                resetReportState()
            }
            notifyChanged()
        }
    }

    private fun onConnected(device: BluetoothDevice) {
        val next = pending
        // Until the link has settled this is still part of the attempt, so keep its count.
        val t = target
        val n = attempt
        heardFromHost = false
        clearLinkState()
        connected = device
        lastError = null
        resetReportState()
        if (next != null && next.address != device.address) {
            // The user picked another host while this one was still connecting.
            target = next
            dropForSwitch(device)
            return
        }
        pending = null
        target = t
        attempt = n
        handler.postDelayed(settle, SETTLE_MS)
        handler.postDelayed(silenceCheck, SILENCE_CHECK_MS)
    }

    /** The host sent its keyboard LED state, so it has a working keyboard for us. */
    private fun onHostLeds(value: Int) {
        leds = value
        val address = connected?.address
        if (address != null && !heardFromHost) {
            heardFromHost = true
            reopened = false
            refusedBy = null
            val known = prefs().getStringSet(KEY_SENDS_LEDS, emptySet())!!
            if (address !in known) prefs().edit().putStringSet(KEY_SENDS_LEDS, known + address).apply()
        }
        notifyChanged()
    }

    private fun onSilenceCheck() {
        val device = connected ?: return
        if (heardFromHost) return
        val sendsLeds = device.address in prefs().getStringSet(KEY_SENDS_LEDS, emptySet())!!
        if (!sendsLeds && refusedBy != device.address) return
        if (!reopened) {
            Log.w(TAG, "connected but the host is silent, reopening the link")
            reopened = true
            target = device
            dropForSwitch(device)
        } else if (sendsLeds) {
            Log.w(TAG, "host is still silent, it has no input device for us")
            reopened = false
            refusedBy = device.address
            // Cleared first, so the disconnect is not taken for a dropped link and retried.
            clearLinkState()
            reportFailure(device)
            runCatching { hid?.disconnect(device) }
        }
        notifyChanged()
    }

    private fun onSettled() {
        val device = connected ?: return
        Log.i(TAG, "link settled")
        settled = true
        target = null
        attempt = 0
        reconnects = 0
        registerAttempts = 0
        failedHost = null
        userDisconnected = false
        rememberHost(device)
        notifyChanged()
    }

    private fun onDisconnected(device: BluetoothDevice) {
        val wasConnected = connected?.address == device.address
        val refused = wasConnected && !settled
        if (wasConnected) {
            handler.removeCallbacks(settle)
            connected = null
            settled = false
            resetReportState()
        }
        val next = pending
        if (next != null) {
            // Host switching: the old host is gone (or its attempt ended), now connect the new one.
            handler.removeCallbacks(switchTimeout)
            pending = null
            target = next
            attempt = 0
            connectInternal(next)
            return
        }
        // The stack can report one failure twice; only the first counts.
        if (refused || (awaitingConnect && connecting?.address == device.address)) {
            if (refused) {
                Log.w(TAG, "host closed the link as soon as it opened")
                refusedBy = device.address
            }
            onAttemptFailed(device, refused)
        } else if (wasConnected) {
            connecting = null
            scheduleReconnect()
        } else if (target == null && connecting?.address == device.address) {
            connecting = null
        }
    }

    /** The link dropped without the user asking: out of range, host asleep, host restarted. */
    private fun scheduleReconnect() {
        handler.removeCallbacks(reconnect)
        if (!mayReconnect()) return
        val delay = Backoff.reconnectDelay(reconnects + 1) ?: return
        reconnects++
        Log.i(TAG, "reconnect $reconnects in $delay ms")
        handler.postDelayed(reconnect, delay)
    }

    private fun mayReconnect() =
        wantRegistered && !userDisconnected && prefs().getBoolean(KEY_AUTO, true)

    /** One quiet attempt at the last host. A failure schedules the next one. */
    private fun reconnectNow() {
        handler.removeCallbacks(reconnect)
        if (!registered || !idle() || !mayReconnect()) return
        val d = lastHost()?.let { a -> runCatching { adapter?.getRemoteDevice(a) }.getOrNull() } ?: return
        if (runCatching { d.bondState }.getOrNull() != BluetoothDevice.BOND_BONDED) return
        Log.i(TAG, "auto-reconnect")
        connectInternal(d)
    }

    // ---------------------------------------------------------------- hosts

    /** Connect to a host, switching away from the current one if needed. */
    fun connect(address: String) = handler.post {
        val a = adapter ?: return@post
        val device = try { a.getRemoteDevice(address) } catch (e: IllegalArgumentException) { return@post }
        beginConnect(device)
    }

    /** Start a user-requested connection (with retries). Runs on [handler]. */
    private fun beginConnect(device: BluetoothDevice) {
        val address = device.address
        val current = connected
        userDisconnected = false
        if (awaitingConnect && pending == null && target?.address == address) return // already on it
        val busyWith = if (awaitingConnect) connecting else null
        clearLinkState(keepConnected = true)
        lastError = null
        failedHost = null
        pending = null
        when {
            current?.address == address -> connecting = null
            !registered -> {
                pending = device
                connecting = null
                if (!wantRegistered) start() else if (hid != null) register()
            }
            current != null -> {
                // One host at a time: drop the current host, then connect in the callback.
                target = device
                pending = device
                releaseAllInternal()
                dropForSwitch(current)
            }
            busyWith != null && busyWith.address == address -> {
                // An automatic attempt is already under way; adopt it as the user's.
                target = device
                attempt = 1
                awaitingConnect = true
                handler.postDelayed(connectTimeout, CONNECT_TIMEOUT_MS)
            }
            busyWith != null -> {
                // The stack ignores a connect while another is in progress, so cancel that first.
                target = device
                pending = device
                dropForSwitch(busyWith)
            }
            else -> {
                target = device
                connectInternal(device)
            }
        }
        notifyChanged()
    }

    /** Disconnect [old]; [onDisconnected] then connects [pending], or the timeout does. */
    private fun dropForSwitch(old: BluetoothDevice) {
        val next = target
        pending = next
        handler.removeCallbacks(switchTimeout)
        handler.postDelayed(switchTimeout, SWITCH_TIMEOUT_MS)
        runCatching { hid?.disconnect(old) }
    }

    private fun onSwitchTimeout() {
        val next = pending ?: return
        Log.w(TAG, "old host never confirmed the disconnect")
        pending = null
        connected = null
        settled = false
        target = next
        attempt = 0
        connectInternal(next)
        notifyChanged()
    }

    private fun connectInternal(device: BluetoothDevice) {
        val p = hid ?: return
        if (discovering) runCatching { adapter?.cancelDiscovery() }
        connecting = device
        attempt++
        handler.removeCallbacks(connectTimeout)
        val ok = runCatching { p.connect(device) }.getOrDefault(false)
        Log.i(TAG, "connect attempt $attempt -> $ok")
        if (ok) {
            awaitingConnect = true
            handler.postDelayed(connectTimeout, CONNECT_TIMEOUT_MS)
        } else {
            onRegistrationLost(device)
        }
        notifyChanged()
    }

    /**
     * connect() is only refused outright when Android no longer has us registered, whatever the
     * last callback said. Retrying the connect can't help: register again, then connect.
     */
    private fun onRegistrationLost(device: BluetoothDevice) {
        Log.w(TAG, "Android no longer has us registered")
        clearLinkState()
        registered = false
        pending = device
        runCatching { hid?.unregisterApp() }
        scheduleReRegister()
    }

    /** The stack drops some connect requests without any callback, so ask it where we stand. */
    private fun onConnectTimeout() {
        val d = connecting ?: return
        if (!awaitingConnect) return
        val p = hid ?: return
        if (runCatching { p.getConnectionState(d) }.getOrNull() == BluetoothProfile.STATE_CONNECTED) {
            onConnected(d)
        } else {
            Log.w(TAG, "connect got no answer, resetting the attempt")
            // Counted as failed first, so the disconnect callback is not counted again.
            onAttemptFailed(d)
            runCatching { p.disconnect(d) }
        }
        notifyChanged()
    }

    private fun onConnectRetry() {
        val t = target ?: return
        if (connected == null && registered) connectInternal(t)
    }

    private fun onAttemptFailed(device: BluetoothDevice, refused: Boolean = false) {
        handler.removeCallbacks(connectTimeout)
        awaitingConnect = false
        val t = target
        if (t == null) {
            // An automatic reconnect: stay quiet and try again later.
            connecting = null
            attempt = 0
            if (refused && reconnects >= MAX_CONNECT_ATTEMPTS) {
                // It answers but won't take us; more tries won't change that, the user must.
                reportFailure(device)
            } else if (!userDisconnected) {
                scheduleReconnect()
            }
            return
        }
        if (t.address == device.address && attempt < MAX_CONNECT_ATTEMPTS && registered) {
            // Back off: 1.5 s, 3 s, 5 s.
            val delay = longArrayOf(1500, 3000, 5000).getOrElse(attempt - 1) { 5000 }
            connecting = device
            handler.removeCallbacks(connectRetry)
            handler.postDelayed(connectRetry, delay)
            return
        }
        reportFailure(device)
    }

    private fun reportFailure(device: BluetoothDevice) {
        connecting = null
        target = null
        attempt = 0
        failedHost = device.address
        lastError = "${nameOf(device)} didn't accept the connection."
    }

    fun disconnect() = handler.post {
        userDisconnected = true
        val d = connected ?: connecting
        pending = null
        clearLinkState(keepConnected = true)
        connecting = null
        if (d != null) {
            releaseAllInternal()
            runCatching { hid?.disconnect(d) }
        }
        notifyChanged()
    }

    fun setPairingMode(on: Boolean) {
        pairingMode = on
        notifyChanged()
    }

    fun startDiscovery() = handler.post {
        synchronized(found) { found.clear() }
        runCatching { adapter?.startDiscovery() }
        notifyChanged()
    }

    fun stopDiscovery() = handler.post {
        runCatching { adapter?.cancelDiscovery() }
    }

    /** Phone-initiated pairing, for hosts that cannot search for a phone. */
    fun pair(address: String) = handler.post {
        val d = runCatching { adapter?.getRemoteDevice(address) }.getOrNull() ?: return@post
        runCatching { adapter?.cancelDiscovery() }
        pairingMode = true
        val ok = runCatching { d.createBond() }.getOrDefault(false)
        if (!ok) lastError = "Could not start pairing with ${nameOf(d)}."
        notifyChanged()
    }

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                BluetoothAdapter.ACTION_STATE_CHANGED -> {
                    val s = intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, -1)
                    if (s == BluetoothAdapter.STATE_ON && wantRegistered) start()
                    if (s == BluetoothAdapter.STATE_OFF) handler.post {
                        handler.removeCallbacks(registerRetry)
                        handler.removeCallbacks(registerTimeout)
                        registering = false
                        registered = false
                        registerAttempts = 0
                        pending = null
                        clearLinkState()
                        resetReportState()
                        notifyChanged()
                    }
                }
                BluetoothDevice.ACTION_BOND_STATE_CHANGED -> {
                    val d = deviceExtra(intent) ?: return
                    val bond = intent.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, -1)
                    if (bond == BluetoothDevice.BOND_BONDED && pairingMode) {
                        // Hosts treat the phone as a phone, so the phone opens the HID link.
                        // Wait for the host to finish reading our services first.
                        pairingMode = false
                        lastPaired = d.address
                        handler.postDelayed({ connect(d.address) }, 2500)
                    }
                }
                BluetoothDevice.ACTION_ACL_CONNECTED -> {
                    // The last host is back in range (its audio profile connected, say).
                    val d = deviceExtra(intent) ?: return
                    handler.post {
                        if (d.address == lastHost() && idle() && mayReconnect()) {
                            reconnects = 0
                            handler.removeCallbacks(reconnect)
                            handler.postDelayed(reconnect, HOST_BACK_DELAY_MS)
                        }
                    }
                    return
                }
                BluetoothDevice.ACTION_FOUND -> {
                    val d = deviceExtra(intent) ?: return
                    handler.post { synchronized(found) { found[d.address] = d }; notifyChanged() }
                    return
                }
                BluetoothAdapter.ACTION_DISCOVERY_STARTED -> discovering = true
                BluetoothAdapter.ACTION_DISCOVERY_FINISHED -> discovering = false
            }
            notifyChanged()
        }
    }

    @Suppress("DEPRECATION")
    private fun deviceExtra(intent: Intent): BluetoothDevice? =
        if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
        } else {
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
        }

    private fun prefs() = appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun rememberHost(d: BluetoothDevice) {
        val used = prefs().getStringSet(KEY_USED, emptySet())!!.toMutableSet()
        used.add(d.address)
        prefs().edit().putStringSet(KEY_USED, used).putString(KEY_LAST, d.address).apply()
        seenPrefs().edit().putLong(d.address, System.currentTimeMillis()).apply()
    }

    fun forgetHost(address: String) {
        val used = prefs().getStringSet(KEY_USED, emptySet())!!.toMutableSet()
        used.remove(address)
        prefs().edit().putStringSet(KEY_USED, used).apply()
        notifyChanged()
    }

    fun lastHost(): String? = if (initialized) prefs().getString(KEY_LAST, null) else null

    private fun nameOf(d: BluetoothDevice): String =
        runCatching { d.name }.getOrNull()?.takeIf { it.isNotBlank() } ?: d.address

    private fun kindOf(d: BluetoothDevice): String {
        val c = runCatching { d.bluetoothClass }.getOrNull() ?: return "unknown"
        return when (c.majorDeviceClass) {
            BluetoothClass.Device.Major.COMPUTER -> when (c.deviceClass) {
                BluetoothClass.Device.COMPUTER_LAPTOP -> "laptop"
                BluetoothClass.Device.COMPUTER_HANDHELD_PC_PDA,
                BluetoothClass.Device.COMPUTER_PALM_SIZE_PC_PDA -> "tablet"
                else -> "computer"
            }
            BluetoothClass.Device.Major.PHONE -> "phone"
            BluetoothClass.Device.Major.AUDIO_VIDEO -> when (c.deviceClass) {
                BluetoothClass.Device.AUDIO_VIDEO_VIDEO_DISPLAY_AND_LOUDSPEAKER,
                BluetoothClass.Device.AUDIO_VIDEO_VIDEO_MONITOR,
                BluetoothClass.Device.AUDIO_VIDEO_SET_TOP_BOX,
                BluetoothClass.Device.AUDIO_VIDEO_VIDEO_CONFERENCING,
                BluetoothClass.Device.AUDIO_VIDEO_VIDEO_GAMING_TOY,
                BluetoothClass.Device.AUDIO_VIDEO_VCR,
                BluetoothClass.Device.AUDIO_VIDEO_CAMCORDER -> "tv"
                else -> "audio"
            }
            BluetoothClass.Device.Major.PERIPHERAL -> "peripheral"
            BluetoothClass.Device.Major.WEARABLE -> "wearable"
            BluetoothClass.Device.Major.UNCATEGORIZED -> "unknown"
            else -> "other"
        }
    }

    /** Things that can act as a HID host: computers, TVs, tablets, phones. */
    private fun isHostKind(kind: String) = kind in setOf("computer", "laptop", "tablet", "phone", "tv", "unknown")

    private fun seenPrefs() = appContext.getSharedPreferences(PREFS_SEEN, Context.MODE_PRIVATE)

    fun setAutoReconnect(on: Boolean) {
        prefs().edit().putBoolean(KEY_AUTO, on).apply()
        notifyChanged()
    }

    fun clearError() {
        lastError = null
        failedHost = null
        lastPaired = null
        notifyChanged()
    }

    private fun deviceMap(d: BluetoothDevice, used: Set<String>): Map<String, Any?> {
        val kind = kindOf(d)
        return mapOf(
            "address" to d.address,
            "name" to nameOf(d),
            "kind" to kind,
            "host" to isHostKind(kind),
            "used" to used.contains(d.address),
            "lastConnected" to seenPrefs().getLong(d.address, 0L),
            "bonded" to (runCatching { d.bondState }.getOrNull() == BluetoothDevice.BOND_BONDED),
        )
    }

    /** Everything the UI shows, as plain types for the platform channel. */
    fun state(): Map<String, Any?> {
        if (!initialized) return mapOf("initialized" to false)
        val a = adapter
        val used = prefs().getStringSet(KEY_USED, emptySet())!!
        val bonded = try { a?.bondedDevices?.toList() ?: emptyList() } catch (e: SecurityException) { emptyList() }
        val bondedAddrs = bonded.map { it.address }.toSet()
        val foundList = synchronized(found) { found.values.toList() }
            .filter { it.address !in bondedAddrs }
        val live = settledHost()
        val scanMode = try { a?.scanMode } catch (e: SecurityException) { null }
        return mapOf(
            "initialized" to true,
            "hasAdapter" to (a != null),
            "btEnabled" to (a?.isEnabled == true),
            "profileAvailable" to profileAvailable,
            "registered" to registered,
            "serviceRunning" to HidService.running,
            "connected" to live?.address,
            "connectedName" to live?.let { nameOf(it) },
            // A link that has not settled yet still shows as connecting.
            "connecting" to (if (live != null) null else (connecting ?: connected)?.address),
            "pending" to pending?.address,
            "error" to lastError,
            "leds" to leds,
            "discovering" to discovering,
            "discoverable" to (scanMode == BluetoothAdapter.SCAN_MODE_CONNECTABLE_DISCOVERABLE),
            "pairingMode" to pairingMode,
            "failedHost" to failedHost,
            "lastPaired" to lastPaired,
            "attempt" to attempt,
            "lastHost" to lastHost(),
            "autoReconnect" to prefs().getBoolean(KEY_AUTO, true),
            "phoneName" to (try { a?.name } catch (e: SecurityException) { null }),
            "gyroAvailable" to GyroMouse.available(appContext),
            "descriptorVersion" to HidDescriptor.VERSION,
            "hosts" to bonded
                .sortedWith(
                    compareByDescending<BluetoothDevice> { seenPrefs().getLong(it.address, 0L) }
                        .thenBy { nameOf(it).lowercase() },
                )
                .map { deviceMap(it, used) },
            "found" to foundList.map { deviceMap(it, used) },
        )
    }

    private var notifyScheduled = false
    private fun notifyChanged() {
        // Coalesce bursts of changes into one UI update.
        main.post {
            if (notifyScheduled) return@post
            notifyScheduled = true
            main.postDelayed({
                notifyScheduled = false
                for (l in listeners) l()
            }, 16)
        }
    }

    private fun settledHost(): BluetoothDevice? = if (settled) connected else null

    fun connectedName(): String? = settledHost()?.let { nameOf(it) }

    // ---------------------------------------------------------------- reports

    private fun send(id: Int, data: ByteArray) {
        val d = connected ?: return
        val p = hid ?: return
        try {
            p.sendReport(d, id, data)
        } catch (e: Exception) {
            Log.w(TAG, "sendReport failed", e)
        }
    }

    // Keyboard state
    private var modifiers = 0
    private val keys = ArrayList<Int>(6)

    private fun sendKeyboard() {
        val r = ByteArray(8)
        r[0] = modifiers.toByte()
        for (i in 0 until minOf(6, keys.size)) r[2 + i] = keys[i].toByte()
        send(HidDescriptor.ID_KEYBOARD, r)
    }

    /** Press or release one key. Usages 0xE0..0xE7 are modifiers. */
    fun key(usage: Int, down: Boolean) = handler.post {
        if (usage in 0xE0..0xE7) {
            val bit = 1 shl (usage - 0xE0)
            modifiers = if (down) modifiers or bit else modifiers and bit.inv()
        } else if (down) {
            if (!keys.contains(usage)) {
                if (keys.size >= 6) keys.removeAt(0)
                keys.add(usage)
            }
        } else {
            keys.remove(usage)
        }
        sendKeyboard()
    }

    private var typingUntil = 0L

    /** Press and release a key together with extra modifier bits (e.g. Ctrl+C). */
    fun tap(usage: Int, extraModifiers: Int) {
        val now = SystemClock.uptimeMillis()
        val start = maxOf(now, typingUntil)
        typingUntil = start + 24
        handler.postAtTime({
            val saved = modifiers
            modifiers = modifiers or extraModifiers
            keys.add(usage)
            sendKeyboard()
            keys.remove(usage)
            modifiers = saved
        }, start)
        handler.postAtTime({ sendKeyboard() }, start + 12)
    }

    /** Type text by sending one key stroke per character. Unknown characters are skipped. */
    fun typeText(text: String): Int {
        var skipped = 0
        for (c in text) {
            val s = KeyMap.stroke(c)
            if (s == null) { skipped++; continue }
            tap(s.usage, s.modifiers)
        }
        return skipped
    }

    // Mouse state with sub-pixel accumulation and 8 ms coalescing
    private var mouseButtons = 0
    private var accX = 0.0
    private var accY = 0.0
    private var accWheel = 0.0
    private var accPan = 0.0
    private var mouseFlushScheduled = false

    fun mouseMove(dx: Double, dy: Double) = handler.post {
        accX += dx; accY += dy
        scheduleMouseFlush()
    }

    fun scroll(vertical: Double, horizontal: Double) = handler.post {
        accWheel += vertical; accPan += horizontal
        scheduleMouseFlush()
    }

    fun mouseButtons(mask: Int) = handler.post {
        if (mask == mouseButtons) return@post
        mouseButtons = mask
        flushMouse(force = true)
    }

    private fun scheduleMouseFlush() {
        if (mouseFlushScheduled) return
        mouseFlushScheduled = true
        handler.postDelayed({
            mouseFlushScheduled = false
            flushMouse(force = false)
        }, 8)
    }

    private fun flushMouse(force: Boolean) {
        val x = accX.toInt().coerceIn(-32767, 32767)
        val y = accY.toInt().coerceIn(-32767, 32767)
        val w = accWheel.toInt().coerceIn(-127, 127)
        val p = accPan.toInt().coerceIn(-127, 127)
        accX -= x; accY -= y; accWheel -= w; accPan -= p
        if (!force && x == 0 && y == 0 && w == 0 && p == 0) return
        val r = ByteArray(7)
        r[0] = mouseButtons.toByte()
        r[1] = (x and 0xFF).toByte(); r[2] = ((x shr 8) and 0xFF).toByte()
        r[3] = (y and 0xFF).toByte(); r[4] = ((y shr 8) and 0xFF).toByte()
        r[5] = w.toByte()
        r[6] = p.toByte()
        send(HidDescriptor.ID_MOUSE, r)
        // Anything left over (beyond one report's range) goes out next tick.
        if (accX.toInt() != 0 || accY.toInt() != 0 || accWheel.toInt() != 0 || accPan.toInt() != 0) scheduleMouseFlush()
    }

    // Consumer control (media keys)
    fun consumer(usage: Int, down: Boolean) = handler.post {
        val u = if (down) usage else 0
        send(HidDescriptor.ID_CONSUMER, byteArrayOf((u and 0xFF).toByte(), ((u shr 8) and 0xFF).toByte()))
    }

    fun consumerTap(usage: Int) {
        consumer(usage, true)
        handler.postDelayed({ send(HidDescriptor.ID_CONSUMER, byteArrayOf(0, 0)) }, 40)
    }

    // System control: bit 0 power down, bit 1 sleep, bit 2 wake
    fun systemTap(bit: Int) = handler.post {
        send(HidDescriptor.ID_SYSTEM, byteArrayOf((1 shl bit).toByte()))
        handler.postDelayed({ send(HidDescriptor.ID_SYSTEM, byteArrayOf(0)) }, 60)
    }

    // Gamepad
    private val pad = ByteArray(9).also { it[2] = 0x08 } // hat null
    private var padFlushScheduled = false
    private var lastPadButtons = 0

    /**
     * buttons: 16-bit mask, hat: 0..7 clockwise from up or 8 for centred,
     * sticks -127..127, triggers 0..255.
     */
    fun gamepad(buttons: Int, hat: Int, lx: Int, ly: Int, rx: Int, ry: Int, lt: Int, rt: Int) = handler.post {
        pad[0] = (buttons and 0xFF).toByte()
        pad[1] = ((buttons shr 8) and 0xFF).toByte()
        pad[2] = (if (hat in 0..7) hat else 8).toByte()
        pad[3] = lx.coerceIn(-127, 127).toByte()
        pad[4] = ly.coerceIn(-127, 127).toByte()
        pad[5] = rx.coerceIn(-127, 127).toByte()
        pad[6] = ry.coerceIn(-127, 127).toByte()
        pad[7] = lt.coerceIn(0, 255).toByte()
        pad[8] = rt.coerceIn(0, 255).toByte()
        if (buttons != lastPadButtons) {
            // Button changes go out at once; stick moves are coalesced.
            lastPadButtons = buttons
            send(HidDescriptor.ID_GAMEPAD, pad.copyOf())
        } else if (!padFlushScheduled) {
            padFlushScheduled = true
            handler.postDelayed({
                padFlushScheduled = false
                send(HidDescriptor.ID_GAMEPAD, pad.copyOf())
            }, 8)
        }
    }

    /** Release every key and button so nothing stays held on the host. */
    fun releaseAll() = handler.post { releaseAllInternal() }

    private fun releaseAllInternal() {
        val had = connected != null
        modifiers = 0; keys.clear()
        mouseButtons = 0
        pad.fill(0); pad[2] = 0x08; lastPadButtons = 0
        if (had) {
            sendKeyboard()
            send(HidDescriptor.ID_MOUSE, ByteArray(7))
            send(HidDescriptor.ID_CONSUMER, ByteArray(2))
            send(HidDescriptor.ID_GAMEPAD, pad.copyOf())
        }
    }

    private fun resetReportState() {
        modifiers = 0; keys.clear(); mouseButtons = 0
        accX = 0.0; accY = 0.0; accWheel = 0.0; accPan = 0.0
        pad.fill(0); pad[2] = 0x08; lastPadButtons = 0
    }
}
