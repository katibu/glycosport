package com.katibu.glycosport.core

import java.util.Locale

/**
 * Same model as ios/Sources/BridgeCore/GlucoseReading.swift.
 * [glucoseMgdl] is always mg/dL; [unit] is only the display preference.
 */
data class GlucoseReading(
    val glucoseMgdl: Int,
    val unit: Unit,
    val trend: Trend,
    /** When the sensor value was taken (epoch seconds). */
    val sourceTimestamp: Long,
    /** When this phone received it (epoch seconds). */
    val receivedTimestamp: Long,
) {
    init {
        require(glucoseMgdl > 0) { "Glucose must be positive; absence is never 0" }
        require(receivedTimestamp >= sourceTimestamp) { "Received before measured" }
    }

    enum class Unit(val wire: String, val label: String) { MGDL("mgdl", "mg/dL"), MMOL("mmol", "mmol/L") }

    enum class Trend(val wire: String, val symbol: String) {
        DOUBLE_UP("doubleUp", "↑↑"), UP("up", "↑"), UP_RIGHT("upRight", "↗"), FLAT("flat", "→"),
        DOWN_RIGHT("downRight", "↘"), DOWN("down", "↓"), DOUBLE_DOWN("doubleDown", "↓↓"), UNKNOWN("unknown", "?"),
    }

    val displayValue: String get() = displayValue(glucoseMgdl, unit)

    companion object {
        const val SCHEMA_VERSION = 1
        const val MGDL_PER_MMOL = 18.016

        fun displayValue(mgdl: Int, unit: Unit): String = when (unit) {
            Unit.MGDL -> mgdl.toString()
            Unit.MMOL -> String.format(Locale.ROOT, "%.1f", mgdl / MGDL_PER_MMOL)
        }
    }
}

enum class ReadingFreshness { RECENT, DELAYED, STALE, INVALID }

/**
 * The single freshness rule, identical to FreshnessPolicy.swift and both
 * Connect IQ apps (Freshness.mc). Change all of them together.
 */
object FreshnessPolicy {
    const val RECENT_SECONDS = 10 * 60L
    const val DELAYED_SECONDS = 15 * 60L
    const val CLOCK_SKEW_SECONDS = 2 * 60L

    fun classify(sourceTimestamp: Long, now: Long): ReadingFreshness {
        val age = now - sourceTimestamp
        return when {
            age < -CLOCK_SKEW_SECONDS -> ReadingFreshness.INVALID
            age <= RECENT_SECONDS -> ReadingFreshness.RECENT
            age <= DELAYED_SECONDS -> ReadingFreshness.DELAYED
            else -> ReadingFreshness.STALE
        }
    }

    fun isDisplayable(sourceTimestamp: Long, now: Long): Boolean =
        classify(sourceTimestamp, now).let { it == ReadingFreshness.RECENT || it == ReadingFreshness.DELAYED }
}

/** Message for the Garmin Data Field and Glance: the same keys the iPhone sends. */
object GarminPayload {
    fun build(reading: GlucoseReading, now: Long, language: String, rangeLow: Int = 70, rangeHigh: Int = 180): Map<String, Any> {
        val freshness = FreshnessPolicy.classify(reading.sourceTimestamp, now)
        return mapOf(
            "v" to GlucoseReading.SCHEMA_VERSION,
            "sg" to reading.glucoseMgdl,
            "unit" to reading.unit.wire,
            "trend" to reading.trend.wire,
            // Monkey C only accepts 32-bit Number here; a Kotlin Long would
            // arrive as Long and be rejected by the watch.
            "ts" to reading.sourceTimestamp.toInt(),
            "received" to reading.receivedTimestamp.toInt(),
            "status" to if (freshness == ReadingFreshness.RECENT) "ok" else "delayed",
            "lang" to language,
            // The user's target range, so the watch colours the value like the phone.
            "rl" to rangeLow,
            "rh" to rangeHigh,
        )
    }
}

/** Same rule as the iPhone: in range, high up to 250 mg/dL, critical below range or above 250. */
enum class GlucoseLevel {
    IN_RANGE, HIGH, CRITICAL;

    companion object {
        const val CRITICAL_HIGH = 250

        fun of(mgdl: Int, low: Int, high: Int): GlucoseLevel = when {
            mgdl < low || mgdl > CRITICAL_HIGH -> CRITICAL
            mgdl > high -> HIGH
            else -> IN_RANGE
        }
    }
}
