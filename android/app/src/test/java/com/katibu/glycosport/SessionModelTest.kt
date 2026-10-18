package com.katibu.glycosport

import com.katibu.glycosport.sessions.ActivityAnalyzer
import com.katibu.glycosport.sessions.ActivitySample
import com.katibu.glycosport.sessions.ActivitySummary.Classification
import com.katibu.glycosport.sessions.GlucoseBuckets
import com.katibu.glycosport.sessions.Intervention
import com.katibu.glycosport.sessions.InterventionAnalyzer
import com.katibu.glycosport.sessions.SessionGrouper
import com.katibu.glycosport.sessions.StoredGlucose
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Test

/** Same cases as the iPhone's BridgeCoreTests for sessions. */
class SessionModelTest {
    private val start = 1_900_000_000L

    private fun sample(
        start: Long = this.start,
        minute: Int,
        subSport: Int = 0,
        zone: Int?,
        glucose: Int?,
        sport: Int = 1,
        hasExplicitStart: Boolean = true,
        elapsedMinute: Int? = null,
        timerState: Int = 3,
    ) = ActivitySample(
        timestamp = start + minute * 60L,
        startTimestamp = if (hasExplicitStart) start else null,
        timerState = timerState,
        elapsedMilliseconds = (elapsedMinute ?: minute) * 60_000L,
        sport = sport, subSport = subSport,
        heartRate = zone?.let { 120 + it * 5 }, averageHeartRate = 125, heartRateZone = zone,
        altitude = 120.0, totalAscent = 15.0, temperature = 21.5, latitude = 41.38, longitude = 2.17,
        glucose = glucose, glucoseTimestamp = glucose?.let { start + minute * 60L },
    )

    @Test fun strengthIsResistance() {
        val summary = ActivityAnalyzer.summary((0 until 4).map { sample(minute = it, subSport = 20, zone = 2, glucose = 120 - it) })!!
        assertEquals(Classification.RESISTANCE, summary.classification)
        assertEquals(120, summary.initialGlucose)
        assertEquals(117, summary.latestGlucose)
        assertEquals(-3, summary.glucoseChange)
    }

    @Test fun prolongedDurationWins() {
        val samples = listOf(sample(minute = 0, subSport = 19, zone = 2, glucose = 130), sample(minute = 95, subSport = 19, zone = 3, glucose = 105))
        assertEquals(Classification.PROLONGED, ActivityAnalyzer.summary(samples)!!.classification)
    }

    @Test fun heartRateZonesGiveAnaerobic() {
        val samples = listOf(2, 4, 5, 4, 3).mapIndexed { index, zone -> sample(minute = index, zone = zone, glucose = 120) }
        assertEquals(Classification.ANAEROBIC, ActivityAnalyzer.summary(samples)!!.classification)
    }

    @Test fun aerobicProfileWithoutZones() {
        val samples = listOf(sample(minute = 0, zone = null, glucose = 120, sport = 17), sample(minute = 46, zone = null, glucose = 112, sport = 17))
        assertEquals(Classification.AEROBIC, ActivityAnalyzer.summary(samples)!!.classification)
    }

    @Test fun storedGlucoseIsPreferredForTheSession() {
        val samples = listOf(sample(minute = 0, zone = 2, glucose = null), sample(minute = 30, zone = 3, glucose = null))
        val stored = listOf(StoredGlucose(start + 5 * 60, 130), StoredGlucose(start + 25 * 60, 110))
        val summary = ActivityAnalyzer.summary(samples, stored)!!
        assertEquals(130, summary.initialGlucose)
        assertEquals(110, summary.latestGlucose)
        assertEquals(120, summary.averageGlucose)
        assertEquals(-20, summary.glucoseChange)
    }

    @Test fun provisionalStartIsMerged() {
        val provisional = sample(start = start - 5, minute = 0, zone = null, glucose = null, hasExplicitStart = false)
        val recorded = listOf(sample(minute = 0, zone = 2, glucose = 125), sample(minute = 1, zone = 2, glucose = 123))
        val groups = SessionGrouper.groups(listOf(provisional) + recorded)
        assertEquals(1, groups.size)
        assertEquals(3, groups.first().size)
        val summary = ActivityAnalyzer.summary(groups.first())!!
        assertEquals(start, summary.startedAt)
        assertEquals(3, summary.sampleCount)
    }

    @Test fun waitingBeforeTheTimerStartsIsNotAGhostSession() {
        // Three minutes waiting for GPS: the watch sends a stopped sample with no start time.
        val waiting = sample(start = start - 180, minute = 0, zone = null, glucose = null, hasExplicitStart = false, timerState = 0)
        val recorded = listOf(sample(minute = 0, zone = 2, glucose = 125), sample(minute = 1, zone = 2, glucose = 123))
        val groups = SessionGrouper.groups(listOf(waiting) + recorded)
        assertEquals(1, groups.size)
        assertEquals(start, ActivityAnalyzer.summary(groups.first())!!.startedAt)
    }

    @Test fun nearbyActivitiesStaySeparate() {
        val samples = listOf(sample(minute = 0, zone = 2, glucose = 125), sample(start = start + 600, minute = 0, zone = 2, glucose = 120))
        assertEquals(2, SessionGrouper.groups(samples).size)
    }

    @Test fun finalSampleWithoutStartAfterPauseIsMerged() {
        val samples = listOf(
            sample(minute = 0, zone = 2, glucose = 125),
            sample(minute = 30, zone = 2, glucose = 115),
            sample(minute = 45, zone = null, glucose = null, hasExplicitStart = false, elapsedMinute = 30),
        )
        val groups = SessionGrouper.groups(samples)
        assertEquals(1, groups.size)
        assertEquals(3, groups.first().size)
    }

    @Test fun zeroedStopSampleIsMergedAndNotExported() {
        val samples = listOf(
            sample(minute = 0, zone = 2, glucose = 130),
            sample(minute = 25, zone = 2, glucose = 115),
            sample(minute = 25, zone = null, glucose = null, hasExplicitStart = false, elapsedMinute = 0, timerState = 0),
        )
        val groups = SessionGrouper.groups(samples)
        assertEquals(1, groups.size)
        val summary = ActivityAnalyzer.summary(groups.first())!!
        assertEquals(25, summary.durationMinutes)
        assertEquals(3, summary.sampleCount)
        assertEquals(2, SessionGrouper.exportableSamples(groups.first()).size)
    }

    @Test fun glucoseChangesAt15_30And60Minutes() {
        val intervention = Intervention(sessionStart = start, timestamp = start + 10 * 60, kind = Intervention.Kind.CARBOHYDRATES, amount = 15.0)
        val glucose = listOf(
            StoredGlucose(start + 5 * 60, 100), StoredGlucose(start + 25 * 60, 112),
            StoredGlucose(start + 40 * 60, 125), StoredGlucose(start + 70 * 60, 118),
        )
        val response = InterventionAnalyzer.response(intervention, glucose)
        assertNotNull(response)
        assertEquals(100, response!!.baseline)
        assertEquals(12, response.change(15))
        assertEquals(25, response.change(30))
        assertEquals(18, response.change(60))
    }

    @Test fun oneMedianValuePerFiveMinutes() {
        val result = GlucoseBuckets.fiveMinute(listOf(
            StoredGlucose(start, 180), StoredGlucose(start + 20, 110), StoredGlucose(start + 40, 120), StoredGlucose(start + 300, 125),
        ))
        assertEquals(listOf(120, 125), result.map { it.glucose })
    }
}
