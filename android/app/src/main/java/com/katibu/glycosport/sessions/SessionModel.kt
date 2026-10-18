package com.katibu.glycosport.sessions

import com.katibu.glycosport.core.t
import java.util.UUID
import kotlin.math.abs
import kotlin.math.roundToInt

// Port of ios/App/Glycosport/ActivityAnalysis.swift. Times are epoch seconds.

/** One telemetry sample sent by the Garmin Data Field during an activity. */
data class ActivitySample(
    val timestamp: Long,
    val startTimestamp: Long?,
    val timerState: Int,
    val elapsedMilliseconds: Long,
    val sport: Int? = null,
    val subSport: Int? = null,
    val heartRate: Int? = null,
    val averageHeartRate: Int? = null,
    val heartRateZone: Int? = null,
    val power: Int? = null,
    val averagePower: Int? = null,
    val speed: Double? = null,
    val cadence: Int? = null,
    val distance: Double? = null,
    val calories: Int? = null,
    val altitude: Double? = null,
    val totalAscent: Double? = null,
    val temperature: Double? = null,
    val latitude: Double? = null,
    val longitude: Double? = null,
    val glucose: Int? = null,
    val glucoseTimestamp: Long? = null,
    val temporaryTargetMinutes: Int? = null,
    val hrvRMSSD: Double? = null,
) {
    val id: String get() = "${startTimestamp ?: timestamp}-$timestamp"
}

data class StoredGlucose(val timestamp: Long, val glucose: Int)

/** Carbohydrates or insulin the user already took. Never a recommendation. */
data class Intervention(
    val id: String = UUID.randomUUID().toString(),
    val sessionStart: Long,
    val timestamp: Long,
    val kind: Kind,
    val amount: Double,
    val source: Source = Source.MANUAL,
) {
    enum class Kind(val wire: String, val unit: String) {
        CARBOHYDRATES("carbohydrates", "g"), INSULIN("insulin", "U");

        val title: String get() = when (this) {
            CARBOHYDRATES -> t("Hidrats de carboni (CH)", "Hidratos de carbono (CH)", "Carbohydrates (CH)")
            INSULIN -> t("Insulina", "Insulina", "Insulin")
        }
        val shortTitle: String get() = if (this == CARBOHYDRATES) "CH" else t("Insulina", "Insulina", "Insulin")

        companion object {
            fun fromWire(value: String?) = entries.firstOrNull { it.wire == value }
        }
    }

    enum class Source(val wire: String) { MANUAL("manual"), GARMIN("garmin") }

    val formattedAmount: String
        get() = if (kind == Kind.CARBOHYDRATES) "${amount.roundToInt()} ${kind.unit}"
        else String.format(java.util.Locale.ROOT, "%.1f %s", amount, kind.unit)
}

data class GlucoseResponse(val baseline: Int, val after15: Int?, val after30: Int?, val after60: Int?) {
    fun change(minutes: Int): Int? = when (minutes) {
        15 -> after15
        30 -> after30
        60 -> after60
        else -> null
    }?.minus(baseline)
}

object InterventionAnalyzer {
    fun response(intervention: Intervention, glucose: List<StoredGlucose>): GlucoseResponse? {
        val ordered = glucose.sortedBy { it.timestamp }
        val baseline = ordered.lastOrNull {
            it.timestamp <= intervention.timestamp && intervention.timestamp - it.timestamp <= 15 * 60
        } ?: return null
        fun nearest(target: Long) = ordered.minByOrNull { abs(it.timestamp - target) }
            ?.takeIf { abs(it.timestamp - target) <= 8 * 60 }?.glucose
        return GlucoseResponse(
            baseline.glucose,
            nearest(intervention.timestamp + 15 * 60),
            nearest(intervention.timestamp + 30 * 60),
            nearest(intervention.timestamp + 60 * 60),
        )
    }
}

data class ActivitySummary(
    val startedAt: Long,
    val durationMinutes: Int,
    val classification: Classification,
    val classificationReason: String,
    val averageHeartRate: Int?,
    val averageGlucose: Int?,
    val initialGlucose: Int?,
    val latestGlucose: Int?,
    val glucoseChange: Int?,
    val sampleCount: Int,
    val sport: Int?,
    val subSport: Int?,
    val averageTemperature: Double?,
    val customName: String? = null,
    val initialHRV: Double? = null,
    val finalHRV: Double? = null,
    val averageHRV: Double? = null,
) {
    enum class Classification(val wire: String) {
        AEROBIC("aerobic"), ANAEROBIC("anaerobic"), RESISTANCE("resistance"), PROLONGED("prolonged"), INSUFFICIENT_DATA("insufficientData");

        val title: String get() = when (this) {
            AEROBIC -> t("Aeròbica", "Aeróbica", "Aerobic")
            ANAEROBIC -> t("Anaeròbica", "Anaeróbica", "Anaerobic")
            RESISTANCE -> t("Resistència", "Resistencia", "Resistance")
            PROLONGED -> t("Activitat prolongada", "Actividad prolongada", "Prolonged activity")
            INSUFFICIENT_DATA -> t("Dades insuficients", "Datos insuficientes", "Insufficient data")
        }
    }

    val activityName: String get() = customName?.takeIf { it.isNotBlank() } ?: garminActivityName

    val garminActivityName: String
        get() {
            if (subSport == 19) return t("Flexibilitat / ioga", "Flexibilidad / yoga", "Flexibility / yoga")
            if (subSport == 20) return t("Força", "Fuerza", "Strength")
            return when (sport) {
                1 -> t("Cursa", "Carrera", "Running")
                2 -> t("Ciclisme", "Ciclismo", "Cycling")
                5 -> t("Natació", "Natación", "Swimming")
                10 -> t("Entrenament", "Entrenamiento", "Training")
                11 -> t("Marxa", "Caminata", "Walking")
                17 -> t("Senderisme", "Senderismo", "Hiking")
                else -> t("Activitat Garmin", "Actividad Garmin", "Garmin activity")
            }
        }
}

object ActivityAnalyzer {
    fun summary(samples: List<ActivitySample>, storedGlucose: List<StoredGlucose> = emptyList()): ActivitySummary? {
        if (samples.isEmpty()) return null
        val ordered = samples.sortedBy { it.timestamp }
        val first = ordered.first()
        val duration = maxOf(0L, (ordered.maxOf { it.elapsedMilliseconds }) / 60_000).toInt()
        val zones = ordered.mapNotNull { it.heartRateZone }
        val highShare = if (zones.isEmpty()) 0.0 else zones.count { it >= 4 }.toDouble() / zones.size
        val activeShare = if (zones.isEmpty()) 0.0 else zones.count { it in 2..3 }.toDouble() / zones.size
        val subSport = ordered.mapNotNull { it.subSport }.lastOrNull()
        val sport = ordered.mapNotNull { it.sport }.lastOrNull()

        val (classification, reason) = when {
            duration >= 90 -> ActivitySummary.Classification.PROLONGED to
                t("Durada igual o superior a 90 minuts.", "Duración igual o superior a 90 minutos.", "Duration of 90 minutes or longer.")
            subSport == 19 || subSport == 20 || sport == 10 -> ActivitySummary.Classification.RESISTANCE to
                t("Perfil Garmin de força o flexibilitat.", "Perfil Garmin de fuerza o flexibilidad.", "Garmin strength or flexibility profile.")
            zones.size >= 3 && highShare >= 0.30 -> ActivitySummary.Classification.ANAEROBIC to
                t("Almenys el 30% de les mostres són a les zones 4–5.", "Al menos el 30% de las muestras están en las zonas 4–5.", "At least 30% of samples are in zones 4–5.")
            zones.size >= 3 && activeShare >= 0.50 -> ActivitySummary.Classification.AEROBIC to
                t("Almenys el 50% de les mostres són a les zones 2–3.", "Al menos el 50% de las muestras están en las zonas 2–3.", "At least 50% of samples are in zones 2–3.")
            duration >= 10 && sport in listOf(1, 2, 5, 11, 17) -> ActivitySummary.Classification.AEROBIC to
                t("Classificació estimada segons el perfil d’activitat Garmin; no s’han rebut prou dades de zones cardíaques.",
                    "Clasificación estimada según el perfil de actividad Garmin; no se han recibido suficientes datos de zonas cardíacas.",
                    "Estimated from the Garmin activity profile; not enough heart-rate zone data was received.")
            else -> ActivitySummary.Classification.INSUFFICIENT_DATA to
                t("Encara no hi ha prou durada o dades de freqüència cardíaca.", "Todavía no hay suficiente duración o datos de frecuencia cardíaca.", "There is not enough duration or heart-rate data yet.")
        }

        val start = ordered.mapNotNull { it.startTimestamp }.minOrNull() ?: (first.timestamp - first.elapsedMilliseconds / 1000)
        val end = ordered.last().timestamp
        val reconciled = storedGlucose.filter { it.timestamp in start..end }.sortedBy { it.timestamp }.map { it.glucose }
        val glucose = reconciled.ifEmpty { ordered.mapNotNull { it.glucose } }
        val hrv = ordered.mapNotNull { it.hrvRMSSD }
        return ActivitySummary(
            startedAt = start,
            durationMinutes = duration,
            classification = classification,
            classificationReason = reason,
            averageHeartRate = average(ordered.mapNotNull { it.heartRate }),
            averageGlucose = average(glucose),
            initialGlucose = glucose.firstOrNull(),
            latestGlucose = glucose.lastOrNull(),
            glucoseChange = glucose.firstOrNull()?.let { initial -> glucose.lastOrNull()?.minus(initial) },
            sampleCount = ordered.size,
            sport = sport,
            subSport = subSport,
            averageTemperature = ordered.mapNotNull { it.temperature }.takeIf { it.isNotEmpty() }?.average(),
            initialHRV = hrv.firstOrNull(),
            finalHRV = hrv.lastOrNull(),
            averageHRV = hrv.takeIf { it.isNotEmpty() }?.average(),
        )
    }

    private fun average(values: List<Int>): Int? = if (values.isEmpty()) null else values.average().roundToInt()
}

object SessionGrouper {
    const val PRE_START_SECONDS = 15 * 60L

    /**
     * Garmin can emit a timer-state sample before startTime exists; attach it
     * to a nearby explicit start instead of creating an empty extra session.
     */
    fun groups(samples: List<ActivitySample>): List<List<ActivitySample>> {
        val explicitStarts = samples.mapNotNull { it.startTimestamp }.toSortedSet().toList()
        return samples.groupBy { sample ->
            val inferred = sample.timestamp - sample.elapsedMilliseconds / 1000
            sample.startTimestamp ?: matchingExplicitStart(sample, inferred, explicitStarts) ?: inferred
        }.values.map { group -> group.sortedBy { it.timestamp } }
    }

    fun exportableSamples(group: List<ActivitySample>): List<ActivitySample> {
        val hasExplicit = group.any { it.startTimestamp != null && it.elapsedMilliseconds > 0 }
        if (!hasExplicit) return group
        return group.filterNot { it.startTimestamp == null && it.elapsedMilliseconds == 0L && it.timerState != 3 }
    }

    private fun matchingExplicitStart(sample: ActivitySample, inferred: Long, starts: List<Long>): Long? {
        starts.map { it to abs(it - inferred) }.filter { it.second <= 120 }.minByOrNull { it.second }?.let { return it.first }
        val elapsed = sample.elapsedMilliseconds / 1000
        // Waiting on the start screen (GPS, a gel) sends samples before the timer has a
        // start: they belong to the start that follows within 15 minutes.
        if (elapsed == 0L) starts.firstOrNull { it - sample.timestamp in 0..PRE_START_SECONDS }?.let { return it }
        // A stop sample may lose startTime; elapsed excludes pauses, so attach it
        // to the latest start whose wall-clock window can contain it.
        if (elapsed == 0L && sample.timerState != 3) {
            return starts.reversed().firstOrNull { start ->
                val wall = sample.timestamp - start
                wall in 0..(12 * 3600)
            }
        }
        return starts.reversed().firstOrNull { start ->
            val wall = sample.timestamp - start
            wall >= 0 && elapsed > 0 && wall + 120 >= elapsed && wall - elapsed <= 12 * 3600
        }
    }
}

object GlucoseBuckets {
    fun deduplicated(samples: List<StoredGlucose>): List<StoredGlucose> =
        samples.associateBy { it.timestamp }.values.sortedBy { it.timestamp }

    /** One median value per five-minute interval, as on the iPhone. */
    fun fiveMinute(samples: List<StoredGlucose>): List<StoredGlucose> =
        samples.groupBy { it.timestamp / 300 }.toSortedMap().values.map { bucket ->
            val ordered = bucket.sortedBy { it.timestamp }
            val values = bucket.map { it.glucose }.sorted()
            StoredGlucose(ordered[ordered.size / 2].timestamp, values[values.size / 2])
        }
}
