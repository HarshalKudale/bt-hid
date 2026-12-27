package com.harshalkudale.bthid

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import kotlin.math.abs
import kotlin.math.sqrt

/**
 * Air mouse: while active, turning the phone moves the cursor.
 *
 * Left/right uses rotation around the real-world vertical axis (taken from the
 * gravity sensor), so it works whether the phone is held upright or flat.
 * Up/down uses rotation around the phone's own left-right axis.
 */
object GyroMouse : SensorEventListener {
    private var manager: SensorManager? = null
    private var gyro: Sensor? = null
    private var gravitySensor: Sensor? = null
    private val gravity = floatArrayOf(0f, 0f, 9.81f)
    private var lastTimestamp = 0L
    private var sensitivity = 1.0
    @Volatile var active = false
        private set

    /** Counts per radian at sensitivity 1. About 25 degrees crosses a 1080p screen. */
    private const val GAIN = 2400.0
    /** Ignore tiny rotation (rad/s) so a still hand doesn't drift. */
    private const val DEAD_BAND = 0.025

    fun available(context: Context): Boolean =
        context.getSystemService(SensorManager::class.java)?.getDefaultSensor(Sensor.TYPE_GYROSCOPE) != null

    fun start(context: Context, sensitivity: Double) {
        this.sensitivity = sensitivity
        if (active) return
        val m = context.getSystemService(SensorManager::class.java) ?: return
        val g = m.getDefaultSensor(Sensor.TYPE_GYROSCOPE) ?: return
        manager = m
        gyro = g
        gravitySensor = m.getDefaultSensor(Sensor.TYPE_GRAVITY) ?: m.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        lastTimestamp = 0L
        active = true
        val h = HidController.handler
        m.registerListener(this, g, SensorManager.SENSOR_DELAY_GAME, h)
        gravitySensor?.let { m.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME, h) }
    }

    fun stop() {
        if (!active) return
        active = false
        manager?.unregisterListener(this)
    }

    override fun onSensorChanged(e: SensorEvent) {
        when (e.sensor.type) {
            Sensor.TYPE_GRAVITY, Sensor.TYPE_ACCELEROMETER -> {
                // Low-pass so hand shake on the accelerometer doesn't wobble "up".
                val a = if (e.sensor.type == Sensor.TYPE_GRAVITY) 1f else 0.1f
                for (i in 0..2) gravity[i] = gravity[i] + a * (e.values[i] - gravity[i])
            }
            Sensor.TYPE_GYROSCOPE -> {
                if (!active) return
                val ts = e.timestamp
                val prev = lastTimestamp
                lastTimestamp = ts
                if (prev == 0L) return
                val dt = (ts - prev) / 1e9
                if (dt <= 0 || dt > 0.1) return
                val wx = e.values[0].toDouble()
                val wy = e.values[1].toDouble()
                val wz = e.values[2].toDouble()
                val gn = sqrt((gravity[0] * gravity[0] + gravity[1] * gravity[1] + gravity[2] * gravity[2]).toDouble())
                if (gn < 1e-3) return
                // Rotation rate around world "up" (yaw) and the phone's x axis (pitch).
                val yaw = (wx * gravity[0] + wy * gravity[1] + wz * gravity[2]) / gn
                val pitch = wx
                val y = if (abs(yaw) < DEAD_BAND) 0.0 else yaw
                val p = if (abs(pitch) < DEAD_BAND) 0.0 else pitch
                if (y == 0.0 && p == 0.0) return
                val k = GAIN * sensitivity * dt
                HidController.mouseMove(-y * k, -p * k)
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
}
