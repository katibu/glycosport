package com.katibu.glycosport.source

import android.content.Context
import com.katibu.glycosport.core.GlucoseReading
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONArray
import org.json.JSONObject

/** One MiniMed Mobile notification seen by the listener. Kept on this phone only. */
data class CapturedNotification(
    val at: Long,
    val packageName: String,
    val accepted: Boolean,
    /** Why it was (not) used as a reading. */
    val outcome: String,
    /** Text with digits replaced by '#': safe to share. */
    val maskedShape: String,
    /** Full text, shown only on this phone to validate the parser. */
    val text: String,
)

/**
 * Latest reading and a bounded log of captured notifications, persisted in
 * private app storage. A notification that repeats the current reading does
 * not replace it, so an unchanged notification never looks newer.
 */
class ReadingRepository private constructor(context: Context) {
    private val preferences = context.getSharedPreferences("readings", Context.MODE_PRIVATE)
    private val _latest = MutableStateFlow(loadLatest())
    private val _captures = MutableStateFlow(loadCaptures())
    private val _history = MutableStateFlow(loadHistory())
    val latest: StateFlow<GlucoseReading?> = _latest.asStateFlow()
    /** Readings of the last 24 h, oldest first, for the chart. */
    val history: StateFlow<List<GlucoseReading>> = _history.asStateFlow()
    val captures: StateFlow<List<CapturedNotification>> = _captures.asStateFlow()

    /**
     * The one entry point for every source (today the MiniMed Mobile notification; a LibreLinkUp,
     * Dexcom or xDrip+ source would call it the same way). The reading carries the sensor's own
     * time, never the time it reached the phone. Returns true when [reading] is new and should be
     * sent to the watch.
     */
    @Synchronized
    fun offer(reading: GlucoseReading): Boolean {
        val current = _latest.value
        if (current != null &&
            current.glucoseMgdl == reading.glucoseMgdl &&
            current.sourceTimestamp >= reading.sourceTimestamp - 30
        ) return false
        if (current != null && reading.sourceTimestamp < current.sourceTimestamp) return false
        _latest.value = reading
        val oldest = reading.sourceTimestamp - 24 * 3600
        val history = (_history.value + reading).filter { it.sourceTimestamp >= oldest }.takeLast(HISTORY_CAPACITY)
        _history.value = history
        preferences.edit()
            .putString(LATEST, encode(reading).toString())
            .putString(HISTORY, JSONArray(history.map(::encode)).toString())
            .apply()
        return true
    }

    @Synchronized
    fun record(capture: CapturedNotification) {
        val updated = (listOf(capture) + _captures.value).take(CAPACITY)
        _captures.value = updated
        preferences.edit().putString(CAPTURES, JSONArray(updated.map(::encode)).toString()).apply()
    }

    fun clearCaptures() {
        _captures.value = emptyList()
        preferences.edit().remove(CAPTURES).apply()
    }

    private fun loadLatest(): GlucoseReading? =
        preferences.getString(LATEST, null)?.let { runCatching { decodeReading(JSONObject(it)) }.getOrNull() }

    private fun loadHistory(): List<GlucoseReading> =
        preferences.getString(HISTORY, null)?.let { raw ->
            runCatching {
                val array = JSONArray(raw)
                (0 until array.length()).map { decodeReading(array.getJSONObject(it)) }
            }.getOrNull()
        } ?: emptyList()

    private fun loadCaptures(): List<CapturedNotification> =
        preferences.getString(CAPTURES, null)?.let { raw ->
            runCatching {
                val array = JSONArray(raw)
                (0 until array.length()).map { decodeCapture(array.getJSONObject(it)) }
            }.getOrNull()
        } ?: emptyList()

    companion object {
        private const val LATEST = "latest"
        private const val CAPTURES = "captures"
        private const val HISTORY = "history"
        const val CAPACITY = 50
        const val HISTORY_CAPACITY = 24 * 12 + 12

        @Volatile private var instance: ReadingRepository? = null

        fun get(context: Context): ReadingRepository =
            instance ?: synchronized(this) {
                instance ?: ReadingRepository(context.applicationContext).also { instance = it }
            }

        fun encode(reading: GlucoseReading) = JSONObject()
            .put("sg", reading.glucoseMgdl).put("unit", reading.unit.name).put("trend", reading.trend.name)
            .put("ts", reading.sourceTimestamp).put("received", reading.receivedTimestamp)

        fun decodeReading(json: JSONObject) = GlucoseReading(
            glucoseMgdl = json.getInt("sg"),
            unit = GlucoseReading.Unit.valueOf(json.getString("unit")),
            trend = GlucoseReading.Trend.valueOf(json.getString("trend")),
            sourceTimestamp = json.getLong("ts"),
            receivedTimestamp = json.getLong("received"),
        )

        private fun encode(capture: CapturedNotification) = JSONObject()
            .put("at", capture.at).put("package", capture.packageName).put("accepted", capture.accepted)
            .put("outcome", capture.outcome).put("shape", capture.maskedShape).put("text", capture.text)

        private fun decodeCapture(json: JSONObject) = CapturedNotification(
            at = json.getLong("at"),
            packageName = json.getString("package"),
            accepted = json.getBoolean("accepted"),
            outcome = json.getString("outcome"),
            maskedShape = json.getString("shape"),
            text = json.getString("text"),
        )
    }
}
