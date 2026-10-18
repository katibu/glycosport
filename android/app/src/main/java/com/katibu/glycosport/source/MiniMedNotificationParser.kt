package com.katibu.glycosport.source

import com.katibu.glycosport.core.GlucoseReading
import com.katibu.glycosport.core.GlucoseReading.Trend
import com.katibu.glycosport.core.GlucoseReading.Unit

/** Text fields of a MiniMed Mobile notification, detached from Android types for testing. */
data class NotificationSnapshot(
    val packageName: String,
    /** When Android posted it (epoch ms). */
    val postTime: Long,
    /** Notification.when as set by the app (epoch ms, 0 if unset). */
    val whenTime: Long,
    val title: String?,
    val text: String?,
    val bigText: String?,
    val subText: String?,
    val ticker: String?,
) {
    val allText: String get() = listOfNotNull(title, text, bigText, subText, ticker).joinToString(" · ")
}

sealed interface ParseResult {
    data class Reading(val reading: GlucoseReading) : ParseResult
    data class NotAReading(val reason: String) : ParseResult
}

/**
 * Reads glucose from MiniMed Mobile's notification (ADR-008). The exact
 * format has not been observed on a real phone yet, so the parser is strict
 * about what counts as glucose and explicit about why it rejects the rest.
 */
object MiniMedNotificationParser {
    val PACKAGES = setOf(
        "com.medtronic.diabetes.minimedmobile.eu",
        "com.medtronic.diabetes.minimedmobile.us",
    )

    private const val MIN_MGDL = 40
    private const val MAX_MGDL = 400
    private const val MAX_WHEN_AGE_MS = 20 * 60 * 1000L
    private const val MAX_WHEN_AHEAD_MS = 2 * 60 * 1000L

    private val withUnit = Regex("""(\d{1,3}(?:[.,]\d)?)\s*(mg\s*/\s*dl|mmol\s*/\s*l)""", RegexOption.IGNORE_CASE)
    // A number followed by any word ("45 min", "50 units", "6 hours") is an alert, not glucose.
    private val bareNumber = Regex("""(?<![\d.,:/])(\d{1,3}(?:[.,]\d)?)(?![\d:/]|[.,]\d|\s*%|\s*\p{L})""")

    fun parse(
        snapshot: NotificationSnapshot,
        receivedAtSeconds: Long,
        allowedPackages: Set<String> = PACKAGES,
    ): ParseResult {
        if (snapshot.packageName !in allowedPackages) return ParseResult.NotAReading("altre paquet")
        val text = snapshot.allText
        if (text.isBlank()) return ParseResult.NotAReading("notificació sense text")

        val (value, unit) = glucose(text) ?: return ParseResult.NotAReading("sense glucosa reconeixible")
        val mgdl = when (unit) {
            Unit.MGDL -> value.toInt()
            Unit.MMOL -> Math.round(value * GlucoseReading.MGDL_PER_MMOL).toInt()
        }
        if (mgdl !in MIN_MGDL..MAX_MGDL) return ParseResult.NotAReading("valor fora del rang del sensor")

        val sourceSeconds = sourceTime(snapshot) / 1000
        if (sourceSeconds > receivedAtSeconds + 120) return ParseResult.NotAReading("hora futura")
        return ParseResult.Reading(
            GlucoseReading(
                glucoseMgdl = mgdl,
                unit = unit,
                trend = trend(text),
                sourceTimestamp = minOf(sourceSeconds, receivedAtSeconds),
                receivedTimestamp = receivedAtSeconds,
            )
        )
    }

    /**
     * `when` is used only if it is plausible (up to 20 min before the post and
     * never after it); otherwise the post time. Never the phone's current
     * time: re-reading an unchanged notification must not make it younger.
     */
    fun sourceTime(snapshot: NotificationSnapshot): Long {
        val candidate = snapshot.whenTime
        val plausible = candidate > 0 &&
            candidate <= snapshot.postTime + MAX_WHEN_AHEAD_MS &&
            snapshot.postTime - candidate <= MAX_WHEN_AGE_MS
        return if (plausible) candidate else snapshot.postTime
    }

    private fun glucose(text: String): Pair<Double, Unit>? {
        withUnit.find(text)?.let { match ->
            val value = match.groupValues[1].replace(',', '.').toDoubleOrNull() ?: return null
            val unit = if (match.groupValues[2].lowercase().startsWith("mmol")) Unit.MMOL else Unit.MGDL
            return value to unit
        }
        // Without a unit, accept only a single unambiguous number. Apps often repeat the same text in
        // text, bigText and ticker, so the same number seen twice still counts as one.
        val numbers = bareNumber.findAll(text).map { it.groupValues[1] }.distinct().toList()
        if (numbers.size != 1) return null
        val raw = numbers.first()
        val value = raw.replace(',', '.').toDoubleOrNull() ?: return null
        val unit = if (raw.contains('.') || raw.contains(',') || value < 30) Unit.MMOL else Unit.MGDL
        return value to unit
    }

    private fun trend(text: String): Trend = when {
        text.contains("⇈") || text.contains("↑↑") -> Trend.DOUBLE_UP
        text.contains("⇊") || text.contains("↓↓") -> Trend.DOUBLE_DOWN
        text.contains("↗") -> Trend.UP_RIGHT
        text.contains("↘") -> Trend.DOWN_RIGHT
        text.contains("↑") -> Trend.UP
        text.contains("↓") -> Trend.DOWN
        text.contains("→") -> Trend.FLAT
        else -> Trend.UNKNOWN
    }

    /** Shape of the text with digits masked, for sharing without values. */
    fun maskedShape(snapshot: NotificationSnapshot): String =
        listOf("title" to snapshot.title, "text" to snapshot.text, "bigText" to snapshot.bigText,
            "subText" to snapshot.subText, "ticker" to snapshot.ticker)
            .filter { it.second != null }
            .joinToString(" | ") { (key, value) -> "$key=" + value!!.replace(Regex("""\d"""), "#") }
}
