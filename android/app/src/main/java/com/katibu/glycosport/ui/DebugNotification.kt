package com.katibu.glycosport.ui

import android.annotation.SuppressLint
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

    // POST_NOTIFICATIONS is declared only in the debug manifest (src/debug); a release build returns above.
    @SuppressLint("NotificationPermission")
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
        // Covers every colour band: low, in range, high, above 250.
        val value = listOf(62, 112, 143, 205, 268).random()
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

/**
 * Debug builds only: a fictitious 45-minute run with heart rate, zones,
 * altitude, glucose every 5 minutes and one CH entry, so the Sessions screens
 * can be seen on an emulator without a Garmin watch. Earlier sessions of other
 * sports show each session header photo: cycling, swimming, walking, yoga, strength.
 */
object DebugSession {
    fun create(context: Context) {
        if (!BuildConfig.DEBUG) return
        add(context, sport = 1, subSport = null, hoursAgo = 0)
        listOf(2 to null, 5 to null, 11 to null, 10 to 19, 10 to 20).forEachIndexed { index, (sport, subSport) ->
            add(context, sport, subSport, hoursAgo = index + 1)
        }
    }

    private fun add(context: Context, sport: Int, subSport: Int?, hoursAgo: Int) {
        val log = com.katibu.glycosport.sessions.ActivityLog.get(context)
        val now = System.currentTimeMillis() / 1000
        val start = now - 55 * 60 - hoursAgo * 3600L
        for (minute in 0..45) {
            val ts = start + minute * 60L
            val hr = 110 + (minute * 1.3).toInt() + if (minute in 20..30) 20 else 0
            log.append(
                mapOf(
                    "v" to 1, "cmd" to "activity", "ts" to ts, "start" to start, "state" to if (minute == 45) 3 else 1,
                    "elapsed" to minute * 60_000L, "sport" to sport, "sub" to subSport, "hr" to hr, "zone" to if (hr > 160) 4 else if (hr > 130) 3 else 2,
                    "alt" to 120.0 + minute * 2.5, "asc" to minute * 2.5, "temp" to 18.0,
                ),
                null,
            )
        }
        val readings = (0..13).map { i ->
            val ts = start + i * 300L
            com.katibu.glycosport.core.GlucoseReading(158 - i * 4, com.katibu.glycosport.core.GlucoseReading.Unit.MGDL,
                com.katibu.glycosport.core.GlucoseReading.Trend.DOWN_RIGHT, ts, ts)
        }
        log.recordGlucose(readings)
        log.summaries.value.firstOrNull { it.startedAt == start }?.let {
            log.addIntervention(it, start + 20 * 60, com.katibu.glycosport.sessions.Intervention.Kind.CARBOHYDRATES, 20.0)
        }
    }
}
