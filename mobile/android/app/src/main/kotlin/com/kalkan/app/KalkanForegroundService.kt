package com.kalkan.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.telephony.SmsManager
import androidx.core.app.NotificationCompat

/**
 * Persistent Android Foreground Service keeping on-device Silero VAD,
 * IMU fall detection and BLE watch telemetry alive even when screen is off.
 * Also provides offline SMS fallback when cellular data/Wi-Fi is unavailable.
 */
class KalkanForegroundService : Service() {

    companion object {
        const val CHANNEL_ID = "kalkan_protection_channel"
        const val NOTIF_ID = 1001
    }

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
        val notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Kalkan Koruma Aktif")
            .setContentText("Ses ve hareket analizi yalnızca cihaz içinde çalışıyor.")
            .setSmallIcon(android.R.drawable.ic_lock_idle_lock)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()

        startForeground(NOTIF_ID, notification)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // MethodChannel / EventChannel streams IMU & audio frames to Flutter Isolate
        return START_STICKY
    }

    fun sendOfflineEmergencySms(phoneE164: String, compactPayload: String) {
        val smsManager = getSystemService(SmsManager::class.java)
        val parts = smsManager.divideMessage(compactPayload)
        smsManager.sendMultipartTextMessage(phoneE164, null, parts, null, null)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Kalkan Sürekli Koruma",
                NotificationManager.IMPORTANCE_LOW
            )
            getSystemService(NotificationManager::class.java)
                .createNotificationChannel(channel)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
