package com.harshalkudale.bthid

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Bridges the Flutter UI to [HidController].
 *
 * Method channel "bthid/control" carries commands; event channel "bthid/state"
 * streams the full state map whenever it changes.
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val REQ_PERMS = 41
        private const val REQ_DISCOVERABLE = 42
        private const val REQ_ENABLE = 43
        private const val REQ_MIC = 44

        /** Input commands; any of them counts as activity for keep awake. */
        private val inputMethods = setOf(
            "key", "tap", "type", "typeTimed", "mouseMove", "mouseButtons", "scroll",
            "consumer", "consumerTap", "system", "gamepad",
        )
    }

    private var permResult: MethodChannel.Result? = null
    private var micResult: MethodChannel.Result? = null
    private var stateSink: EventChannel.EventSink? = null
    private val listener: () -> Unit = { stateSink?.success(stateWithPermissions()) }

    private fun requiredPermissions(): Array<String> {
        val list = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= 31) {
            list += Manifest.permission.BLUETOOTH_CONNECT
            list += Manifest.permission.BLUETOOTH_ADVERTISE
            list += Manifest.permission.BLUETOOTH_SCAN
        } else {
            list += Manifest.permission.ACCESS_FINE_LOCATION
        }
        if (Build.VERSION.SDK_INT >= 33) list += Manifest.permission.POST_NOTIFICATIONS
        return list.toTypedArray()
    }

    private fun missingPermissions() = requiredPermissions().filter {
        checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED
    }

    private fun hasConnectPermission() =
        Build.VERSION.SDK_INT < 31 ||
            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        HidController.init(this)
        KeepAwake.init(this)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "bthid/voice").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    VoiceInput.sink = events
                }

                override fun onCancel(arguments: Any?) {
                    VoiceInput.sink = null
                }
            },
        )

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "bthid/state").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    stateSink = events
                    HidController.listeners.add(listener)
                    events.success(stateWithPermissions())
                }

                override fun onCancel(arguments: Any?) {
                    HidController.listeners.remove(listener)
                    stateSink = null
                }
            },
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bthid/control")
            .setMethodCallHandler { call, result -> handle(call, result) }
    }

    private fun stateWithPermissions(): Map<String, Any?> =
        HidController.state() + KeepAwake.state() + mapOf("missingPermissions" to missingPermissions())

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        fun int(name: String) = (call.argument<Number>(name) ?: 0).toInt()
        fun dbl(name: String) = (call.argument<Number>(name) ?: 0).toDouble()
        fun str(name: String) = call.argument<String>(name) ?: ""
        if (call.method in inputMethods) KeepAwake.noteInput()
        when (call.method) {
            // ---- setup
            "state" -> result.success(stateWithPermissions())
            "requestPermissions" -> {
                val missing = missingPermissions()
                if (missing.isEmpty()) {
                    result.success(true)
                } else {
                    permResult = result
                    requestPermissions(missing.toTypedArray(), REQ_PERMS)
                }
            }
            "startService" -> {
                if (!hasConnectPermission()) {
                    result.success(false)
                } else {
                    HidService.start(this)
                    result.success(true)
                }
            }
            "stopService" -> { HidService.stop(this); result.success(null) }
            "enableBluetooth" -> {
                @Suppress("DEPRECATION")
                runCatching { startActivityForResult(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE), REQ_ENABLE) }
                result.success(null)
            }
            "openBluetoothSettings" -> {
                runCatching { startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS)) }
                result.success(null)
            }
            "makeDiscoverable" -> {
                HidController.setPairingMode(true)
                val seconds = int("seconds").takeIf { it > 0 } ?: 120
                @Suppress("DEPRECATION")
                runCatching {
                    startActivityForResult(
                        Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE)
                            .putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, seconds),
                        REQ_DISCOVERABLE,
                    )
                }
                result.success(null)
            }
            "startDiscovery" -> { HidController.startDiscovery(); result.success(null) }
            "stopDiscovery" -> { HidController.stopDiscovery(); result.success(null) }
            "pair" -> { HidController.pair(str("address")); result.success(null) }
            "connect" -> { HidController.connect(str("address")); result.success(null) }
            "disconnect" -> { HidController.disconnect(); result.success(null) }
            "forget" -> { HidController.forgetHost(str("address")); result.success(null) }

            // ---- input
            "key" -> { HidController.key(int("usage"), call.argument<Boolean>("down") == true); result.success(null) }
            "tap" -> { HidController.tap(int("usage"), int("modifiers")); result.success(null) }
            "type" -> result.success(HidController.typeText(str("text")))
            "mouseMove" -> { HidController.mouseMove(dbl("dx"), dbl("dy")); result.success(null) }
            "mouseButtons" -> { HidController.mouseButtons(int("mask")); result.success(null) }
            "scroll" -> { HidController.scroll(dbl("v"), dbl("h")); result.success(null) }
            "consumer" -> { HidController.consumer(int("usage"), call.argument<Boolean>("down") == true); result.success(null) }
            "consumerTap" -> { HidController.consumerTap(int("usage")); result.success(null) }
            "system" -> { HidController.systemTap(int("bit")); result.success(null) }
            "gamepad" -> {
                val v = call.argument<List<Number>>("v") ?: emptyList()
                if (v.size == 8) {
                    HidController.gamepad(
                        v[0].toInt(), v[1].toInt(), v[2].toInt(), v[3].toInt(),
                        v[4].toInt(), v[5].toInt(), v[6].toInt(), v[7].toInt(),
                    )
                }
                result.success(null)
            }
            "releaseAll" -> { HidController.releaseAll(); result.success(null) }
            "gyro" -> {
                if (call.argument<Boolean>("on") == true) GyroMouse.start(this, dbl("sensitivity").takeIf { it > 0 } ?: 1.0)
                else GyroMouse.stop()
                result.success(GyroMouse.active)
            }
            "setAutoReconnect" -> { HidController.setAutoReconnect(call.argument<Boolean>("on") == true); result.success(null) }
            "clearError" -> { HidController.clearError(); result.success(null) }

            // ---- longer text (snippets, voice typing)
            "typeTimed" -> result.success(TextTyper.type(str("text"), int("interval")))
            "stopTyping" -> { TextTyper.stop(); result.success(null) }

            // ---- keep awake
            "keepAwake" -> {
                KeepAwake.configure(call.argument<Boolean>("on") == true, int("seconds"), str("method"))
                stateSink?.success(stateWithPermissions())
                result.success(null)
            }

            // ---- voice typing
            "voiceAvailable" -> result.success(VoiceInput.available(this))
            "hasMic" -> result.success(checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED)
            "requestMic" -> {
                if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
                    result.success(true)
                } else {
                    micResult = result
                    requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQ_MIC)
                }
            }
            "voiceStart" -> result.success(VoiceInput.start(this, str("language")))
            "voiceStop" -> { VoiceInput.stop(); result.success(null) }
            "voiceCancel" -> { VoiceInput.cancel(); result.success(null) }
            else -> result.notImplemented()
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_PERMS) {
            permResult?.success(missingPermissions().isEmpty())
            permResult = null
            stateSink?.success(stateWithPermissions())
        }
        if (requestCode == REQ_MIC) {
            micResult?.success(checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED)
            micResult = null
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_DISCOVERABLE && resultCode == RESULT_CANCELED) {
            HidController.setPairingMode(false)
        }
        stateSink?.success(stateWithPermissions())
    }

    override fun onPause() {
        super.onPause()
        // Losing focus mid-press (notification shade, a call) must not leave keys held.
        GyroMouse.stop()
        HidController.releaseAll()
        // The microphone is only used while the app is on screen.
        VoiceInput.cancel()
    }

    override fun onDestroy() {
        HidController.listeners.remove(listener)
        VoiceInput.cancel()
        VoiceInput.sink = null
        super.onDestroy()
    }
}
