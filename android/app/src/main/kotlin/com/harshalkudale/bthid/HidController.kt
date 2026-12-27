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
    private const val PREFS_SEEN = "bthid_last_connected"
    private const val PREFS_HOSTINFO = "bthid_host_info"
    private const val MAX_CONNECT_ATTEMPTS = 4

    private lateinit var appContext: Context
    private var initialized = false

    private val thread = HandlerThread("bthid").apply { start() }
    internal val handler = Handler(thread.looper)
    private val executor = Executor { handler.post(it) }
    private val main = Handler(Looper.getMainLooper())

    private var hid: BluetoothHidDevice? = null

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
    /** Input mode the host set on the touchpad collection (3 = multi-touch). */
    @Volatile private var inputMode = 0
    @Volatile private var reportingFlags = 0x03
    @Volatile var wantRegistered = false
        private set
    @Volatile private var pairingMode = false
    @Volatile private var discovering = false
    private val found = LinkedHashMap<String, BluetoothDevice>()
    private var registerAttempts = 0
    private var connectedSince = 0L

    // Connection attempts the user asked for. Hosts (BlueZ especially) often refuse the
    // first try right after pairing while they are still reading the phone's services,
    // so a refused attempt is retried a few times before we call it failed.
    @Volatile private var target: BluetoothDevice? = null
    private var attempt = 0
    @Volatile private var failedHost: String? = null
    @Volatile private var lastPaired: String? = null
    private var autoReconnectDone = false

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
            if (!registered) register()
            return@post
        }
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
        // Some ROMs accept the call but never answer. Give it a few seconds.
        handler.postDelayed({
            if (hid == null && profileAvailable == null) {
                profileAvailable = false
                lastError = "The Bluetooth HID Device profile did not respond on this phone."
                notifyChanged()
            }
        }, 5000)
    }

    /** Disconnect and remove the SDP record. Only for an explicit stop. */
    fun stop() = handler.post {
        wantRegistered = false
        autoReconnectDone = false
        target = null
        pending = null
        releaseAllInternal()
        connected?.let { d -> runCatching { hid?.disconnect(d) } }
        runCatching { hid?.unregisterApp() }
        registered = false
        hid?.let { p -> runCatching { adapter?.closeProfileProxy(BluetoothProfile.HID_DEVICE, p) } }
        hid = null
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
                registered = false
                connected = null
                connecting = null
                notifyChanged()
            }
        }
    }

    private fun register() {
        val p = hid ?: return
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
        if (!ok) {
            lastError = "Could not register as a HID device. Another app may be using it. Close other keyboard, mouse or gamepad apps and try again."
            scheduleReRegister()
        } else {
            lastError = null
        }
        notifyChanged()
    }

    private fun scheduleReRegister() {
        if (!wantRegistered) return
        registerAttempts++
        if (registerAttempts > 6) return
        val delay = (800L shl (registerAttempts - 1)).coerceAtMost(20_000L)
        handler.postDelayed({ if (wantRegistered && !registered) register() }, delay)
    }

    private val callback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(pluggedDevice: BluetoothDevice?, isRegistered: Boolean) {
            Log.i(TAG, "onAppStatusChanged registered=$isRegistered plugged=${pluggedDevice?.address}")
            registered = isRegistered
            if (isRegistered) {
                registerAttempts = 0
                lastError = null
                val next = pending
                if (next != null) {
                    pending = null
                    connectInternal(next)
                } else if (!autoReconnectDone && connected == null) {
                    autoReconnectDone = true
                    val last = lastHost()
                    if (last != null && prefs().getBoolean(KEY_AUTO, true)) {
                        val d = runCatching { adapter?.getRemoteDevice(last) }.getOrNull()
                        if (d != null && runCatching { d.bondState }.getOrNull() == BluetoothDevice.BOND_BONDED) {
                            Log.i(TAG, "auto-reconnect to $last")
                            beginConnect(d)
                        }
                    }
                }
            } else {
                connected = null
                connecting = null
                scheduleReRegister()
            }
            notifyChanged()
        }

        override fun onConnectionStateChanged(device: BluetoothDevice, state: Int) {
            Log.i(TAG, "onConnectionStateChanged ${device.address} state=$state")
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> {
                    if (connected?.address != device.address) inputMode = 0
                    connected = device
                    connecting = null
                    target = null
                    attempt = 0
                    failedHost = null
                    connectedSince = SystemClock.elapsedRealtime()
                    lastError = null
                    rememberHost(device)
                    resetReportState()
                }
                BluetoothProfile.STATE_CONNECTING -> connecting = device
                BluetoothProfile.STATE_DISCONNECTED -> {
                    if (connected?.address == device.address) {
                        connected = null
                        inputMode = 0
                        resetReportState()
                    }
                    if (connecting?.address == device.address) {
                        connecting = null
                        if (pending == null) onAttemptFailed(device)
                    }
                    // Host switching: we dropped the old host, now connect the new one.
                    val next = pending
                    if (next != null && next.address != device.address) {
                        pending = null
                        connectInternal(next)
                    }
                }
            }
            notifyChanged()
        }

        override fun onGetReport(device: BluetoothDevice, type: Byte, id: Byte, bufferSize: Int) {
            val p = hid ?: return
            Log.i(TAG, "onGetReport type=$type id=$id size=$bufferSize")
            val reply: ByteArray? = when (type) {
                BluetoothHidDevice.REPORT_TYPE_INPUT -> HidDescriptor.reportSizes[id.toInt()]?.let { ByteArray(it) }
                BluetoothHidDevice.REPORT_TYPE_FEATURE -> when (id.toInt()) {
                    HidDescriptor.ID_TP_CAPS -> HidDescriptor.touchpadCaps
                    HidDescriptor.ID_TP_CERT -> HidDescriptor.certificationBlob
                    HidDescriptor.ID_TP_INPUT_MODE -> byteArrayOf(inputMode.toByte())
                    HidDescriptor.ID_TP_REPORTING -> byteArrayOf(reportingFlags.toByte())
                    else -> null
                }
                else -> null
            }
            if (reply != null) p.replyReport(device, type, id, reply)
            else p.reportError(device, BluetoothHidDevice.ERROR_RSP_INVALID_RPT_ID)
        }

        override fun onSetReport(device: BluetoothDevice, type: Byte, id: Byte, data: ByteArray) {
            Log.i(TAG, "onSetReport type=$type id=$id len=${data.size}")
            if (type == BluetoothHidDevice.REPORT_TYPE_OUTPUT && id.toInt() == HidDescriptor.ID_KEYBOARD && data.isNotEmpty()) {
                leds = data.last().toInt() and 0xFF
                notifyChanged()
            }
            if (type == BluetoothHidDevice.REPORT_TYPE_FEATURE && data.isNotEmpty()) {
                // Data may or may not start with the report ID; the value is the last byte.
                when (id.toInt()) {
                    HidDescriptor.ID_TP_INPUT_MODE -> {
                        inputMode = data.last().toInt() and 0xFF
                        Log.i(TAG, "host set touchpad input mode $inputMode")
                        if (inputMode == HidDescriptor.INPUT_MODE_TOUCHPAD) {
                            hostInfo().edit().putBoolean("mt_${device.address}", true).apply()
                        }
                        notifyChanged()
                    }
                    HidDescriptor.ID_TP_REPORTING -> reportingFlags = data.last().toInt() and 0xFF
                }
            }
            hid?.reportError(device, BluetoothHidDevice.ERROR_RSP_SUCCESS)
        }

        override fun onSetProtocol(device: BluetoothDevice, protocol: Byte) {
            Log.i(TAG, "onSetProtocol $protocol")
        }

        override fun onInterruptData(device: BluetoothDevice, reportId: Byte, data: ByteArray) {
            if (reportId.toInt() == HidDescriptor.ID_KEYBOARD && data.isNotEmpty()) {
                leds = data.last().toInt() and 0xFF
                notifyChanged()
            }
        }

        override fun onVirtualCableUnplug(device: BluetoothDevice) {
            Log.i(TAG, "virtual cable unplug ${device.address}")
            if (connected?.address == device.address) connected = null
            notifyChanged()
        }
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
        lastError = null
        failedHost = null
        target = device
        attempt = 0
        val address = device.address
        val current = connected
        when {
            current?.address == address -> {}
            !registered -> {
                pending = device
                if (!wantRegistered) start() else if (hid != null) register()
            }
            current != null -> {
                // One host at a time: drop the current host, then connect in the callback.
                pending = device
                releaseAllInternal()
                hid?.disconnect(current)
            }
            else -> connectInternal(device)
        }
        notifyChanged()
    }

    private fun connectInternal(device: BluetoothDevice) {
        val p = hid ?: return
        if (discovering) runCatching { adapter?.cancelDiscovery() }
        connecting = device
        attempt++
        val ok = p.connect(device)
        Log.i(TAG, "connect ${device.address} attempt $attempt -> $ok")
        if (!ok) {
            connecting = null
            onAttemptFailed(device)
        }
        notifyChanged()
    }

    private fun onAttemptFailed(device: BluetoothDevice) {
        val t = target
        if (t != null && t.address == device.address && attempt < MAX_CONNECT_ATTEMPTS && registered) {
            // Back off: 1.5 s, 3 s, 5 s.
            val delay = longArrayOf(1500, 3000, 5000).getOrElse(attempt - 1) { 5000 }
            connecting = device
            handler.postDelayed({
                if (target?.address == device.address && connected == null) {
                    connecting = null
                    connectInternal(device)
                }
            }, delay)
            return
        }
        target = null
        attempt = 0
        failedHost = device.address
        lastError = "${nameOf(device)} didn't accept the connection."
    }

    fun disconnect() = handler.post {
        pending = null
        target = null
        attempt = 0
        val d = connected ?: connecting ?: return@post
        if (connected == null) connecting = null // also cancels a retry that is waiting
        releaseAllInternal()
        hid?.disconnect(d)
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
                    if (s == BluetoothAdapter.STATE_OFF) {
                        registered = false
                        connected = null
                        connecting = null
                    }
                }
                BluetoothDevice.ACTION_BOND_STATE_CHANGED -> {
                    val d = deviceExtra(intent) ?: return
                    val bond = intent.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, -1)
                    if (bond == BluetoothDevice.BOND_BONDED) {
                        // The host reads our descriptor while pairing; remember which version it got.
                        hostInfo().edit().putInt("ver_${d.address}", HidDescriptor.VERSION).apply()
                    }
                    if (bond == BluetoothDevice.BOND_BONDED && pairingMode) {
                        // Hosts treat the phone as a phone, so the phone opens the HID link.
                        // Wait for the host to finish reading our services first.
                        pairingMode = false
                        lastPaired = d.address
                        handler.postDelayed({ connect(d.address) }, 2500)
                    }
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

    private fun hostInfo() = appContext.getSharedPreferences(PREFS_HOSTINFO, Context.MODE_PRIVATE)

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
            "multitouch" to hostInfo().getBoolean("mt_${d.address}", false),
            "pairedVersion" to hostInfo().getInt("ver_${d.address}", 1),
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
        val scanMode = try { a?.scanMode } catch (e: SecurityException) { null }
        return mapOf(
            "initialized" to true,
            "hasAdapter" to (a != null),
            "btEnabled" to (a?.isEnabled == true),
            "profileAvailable" to profileAvailable,
            "registered" to registered,
            "serviceRunning" to HidService.running,
            "connected" to connected?.address,
            "connectedName" to connected?.let { nameOf(it) },
            "connecting" to connecting?.address,
            "pending" to pending?.address,
            "error" to lastError,
            "leds" to leds,
            "discovering" to discovering,
            "discoverable" to (scanMode == BluetoothAdapter.SCAN_MODE_CONNECTABLE_DISCOVERABLE),
            "pairingMode" to pairingMode,
            "failedHost" to failedHost,
            "multitouch" to (connected != null && inputMode == HidDescriptor.INPUT_MODE_TOUCHPAD),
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

    fun connectedName(): String? = connected?.let { nameOf(it) }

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

    // Multi-touch touchpad

    /**
     * Sends one touchpad frame. [flat] is id, tip (0/1), x, y for each contact in
     * logical units (0..TP_LOGICAL_MAX), as produced by the Flutter touch surface.
     */
    fun touchFrame(flat: List<Int>, button: Boolean) = handler.post {
        val contacts = ArrayList<TouchFrame.Contact>(flat.size / 4)
        var i = 0
        while (i + 3 < flat.size) {
            contacts.add(TouchFrame.Contact(flat[i], flat[i + 1] != 0, flat[i + 2], flat[i + 3]))
            i += 4
        }
        // Scan time in 100 microsecond units, wrapping at 16 bits.
        val scan = ((SystemClock.elapsedRealtimeNanos() / 100_000L) and 0xFFFF).toInt()
        send(HidDescriptor.ID_TOUCHPAD, TouchFrame.build(contacts, scan, button))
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
