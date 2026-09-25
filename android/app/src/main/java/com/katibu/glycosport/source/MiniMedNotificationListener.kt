package com.katibu.glycosport.source

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import com.katibu.glycosport.BuildConfig
import com.katibu.glycosport.garmin.GarminBridge
import com.katibu.glycosport.sessions.ActivityLog
import com.katibu.glycosport.core.Preferences
import com.katibu.glycosport.core.t

/**
 * Local glucose source (ADR-008): reads MiniMed Mobile's notification on this
 * phone, without Internet. Read only: it never dismisses, answers or changes
 * the notification.
 */
class MiniMedNotificationListener : NotificationListenerService() {

    override fun onListenerConnected() {
        // Pick up the notification already on screen when access is granted.
        activeNotifications?.forEach(::handle)
    }

    override fun onNotificationPosted(notification: StatusBarNotification) = handle(notification)

    private fun handle(notification: StatusBarNotification) {
        if (notification.packageName !in acceptedPackages) return
        val snapshot = snapshot(notification)
        val now = System.currentTimeMillis() / 1000
        val repository = ReadingRepository.get(this)
        when (val result = MiniMedNotificationParser.parse(snapshot, now, acceptedPackages)) {
            is ParseResult.Reading -> {
                val isNew = repository.offer(result.reading)
                if (isNew) ActivityLog.get(this).recordGlucose(listOf(result.reading))
                repository.record(capture(snapshot, accepted = true, if (isNew) t("lectura nova", "lectura nueva", "new reading") else t("mateixa lectura", "misma lectura", "same reading")))
                if (isNew && Preferences.get(this).garminAutoSend.value) GarminBridge.get(this).send(result.reading)
            }
            is ParseResult.NotAReading -> repository.record(capture(snapshot, accepted = false, result.reason))
        }
    }

    private fun capture(snapshot: NotificationSnapshot, accepted: Boolean, outcome: String) = CapturedNotification(
        at = snapshot.postTime,
        packageName = snapshot.packageName,
        accepted = accepted,
        outcome = outcome,
        maskedShape = MiniMedNotificationParser.maskedShape(snapshot),
        text = snapshot.allText,
    )

    /** Debug builds also accept Glycosport's own test notification (emulator). */
    private val acceptedPackages: Set<String>
        get() = if (BuildConfig.DEBUG) MiniMedNotificationParser.PACKAGES + packageName else MiniMedNotificationParser.PACKAGES

    companion object {
        fun snapshot(notification: StatusBarNotification): NotificationSnapshot {
            val extras = notification.notification.extras
            fun text(key: String) = extras.getCharSequence(key)?.toString()?.takeIf { it.isNotBlank() }
            return NotificationSnapshot(
                packageName = notification.packageName,
                postTime = notification.postTime,
                whenTime = notification.notification.`when`,
                title = text(Notification.EXTRA_TITLE),
                text = text(Notification.EXTRA_TEXT),
                bigText = text(Notification.EXTRA_BIG_TEXT),
                subText = text(Notification.EXTRA_SUB_TEXT),
                ticker = notification.notification.tickerText?.toString()?.takeIf { it.isNotBlank() },
            )
        }
    }
}
