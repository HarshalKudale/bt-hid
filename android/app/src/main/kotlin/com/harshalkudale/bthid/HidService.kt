package com.harshalkudale.bthid

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat

/**
 * Foreground service that keeps the HID registration and connection alive while
 * the screen is off or the app is in the background.
 */
class HidService : Service() {
    companion object {
        private const val CHANNEL = "hid"
        private const val NOTIFICATION_ID = 1
        const val ACTION_DISCONNECT = "com.harshalkudale.bthid.DISCONNECT"
        const val ACTION_STOP = "com.harshalkudale.bthid.STOP"

        @Volatile var running = false
            private set

        fun start(context: Context) {
            val i = Intent(context, HidService::class.java)
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(i) else context.startService(i)
        }

        fun stop(context: Context) {
            context.startService(Intent(context, HidService::class.java).setAction(ACTION_STOP))
        }
    }

    private val listener: () -> Unit = { updateNotification() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        HidController.init(this)
        KeepAwake.init(this)
        createChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                HidController.stop()
                running = false
                ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_DISCONNECT -> HidController.disconnect()
        }
        val type = if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE else 0
        try {
            ServiceCompat.startForeground(this, NOTIFICATION_ID, buildNotification(), type)
        } catch (e: Exception) {
            // Android refuses a connectedDevice service without Bluetooth permission.
            stopSelf()
            return START_NOT_STICKY
        }
        if (!running) {
            running = true
            HidController.listeners.add(listener)
        }
        HidController.start()
        return START_STICKY
    }

    override fun onDestroy() {
        HidController.listeners.remove(listener)
        running = false
        super.onDestroy()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < 26) return
        val nm = getSystemService(NotificationManager::class.java)
        val ch = NotificationChannel(CHANNEL, "Connection", NotificationManager.IMPORTANCE_LOW)
        ch.description = "Shows which device the phone is controlling"
        ch.setShowBadge(false)
        nm.createNotificationChannel(ch)
    }

    private fun pending(action: String, code: Int): PendingIntent =
        PendingIntent.getService(
            this, code,
            Intent(this, HidService::class.java).setAction(action),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

    private fun buildNotification(): Notification {
        val name = HidController.connectedName()
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val b = NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_hid)
            .setContentTitle(if (name != null) "Controlling $name" else "Ready to connect")
            .setContentText(
                when {
                    name != null && KeepAwake.enabled -> "Keeping it awake · keyboard, mouse, gamepad and remote"
                    name != null -> "Keyboard, mouse, gamepad and remote"
                    else -> "Open the app to pick a device"
                },
            )
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(open)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
        if (name != null) b.addAction(0, "Disconnect", pending(ACTION_DISCONNECT, 1))
        b.addAction(0, "Stop", pending(ACTION_STOP, 2))
        return b.build()
    }

    private fun updateNotification() {
        if (!running) return
        getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, buildNotification())
    }
}
