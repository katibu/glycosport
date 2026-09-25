package com.katibu.glycosport.ui

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import com.katibu.glycosport.BuildConfig

/**
 * Debug builds only: posts a notification shaped like a CGM notification so
 * the listener → parser → screen → watch path can be tried on an emulator,
 * where MiniMed Mobile cannot run. The value is fictitious.
 */
object DebugNotification {
    private const val CHANNEL = "debug-test"

    fun post(context: Context) {
        if (!BuildConfig.DEBUG) return
        val manager = context.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED
        ) {
            (context as? android.app.Activity)?.requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 1)
            return
        }
        manager.createNotificationChannel(NotificationChannel(CHANNEL, "Prova", NotificationManager.IMPORTANCE_LOW))
        val value = listOf(98, 112, 126, 143).random()
        val arrow = listOf("↗", "→", "↘").random()
        val notification = Notification.Builder(context, CHANNEL)
            .setSmallIcon(android.R.drawable.stat_notify_sync)
            .setContentTitle("Prova Glycosport")
            .setContentText("$value mg/dL $arrow")
            .setWhen(System.currentTimeMillis())
            .build()
        manager.notify(1, notification)
    }
}
