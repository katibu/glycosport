package com.katibu.glycosport

import com.katibu.glycosport.sessions.ActivityLog
import com.katibu.glycosport.sessions.Intervention
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.Instant

/** Android reads its own exports and the iPhone's (ISO dates, long keys). */
class SessionImportTest {
    private val start = Instant.parse("2026-09-20T08:00:00Z").epochSecond

    @Test fun readsIPhoneSamples() {
        val s = ActivityLog.decodeAnySample(JSONObject("""
            {"timestamp":"2026-09-20T08:10:00Z","startTimestamp":"2026-09-20T08:00:00Z","timerState":1,
             "elapsedMilliseconds":600000,"heartRate":131,"altitude":212.5,"glucose":140,"glucoseTimestamp":"2026-09-20T08:09:00Z"}
        """))!!
        assertEquals(start + 600, s.timestamp)
        assertEquals(start, s.startTimestamp)
        assertEquals(600_000L, s.elapsedMilliseconds)
        assertEquals(131, s.heartRate)
        assertEquals(212.5, s.altitude!!, 0.0)
        assertEquals(start + 540, s.glucoseTimestamp)
        assertNull(s.power)
    }

    @Test fun readsAndroidSamples() {
        val s = ActivityLog.decodeAnySample(JSONObject("""{"ts":${start + 60},"start":$start,"state":1,"elapsed":60000,"hr":120}"""))!!
        assertEquals("$start-${start + 60}", s.id)
        assertEquals(120, s.heartRate)
    }

    @Test fun readsGlucoseFromBothFormats() {
        assertEquals(120, ActivityLog.decodeAnyGlucose(JSONObject("""{"ts":$start,"sg":120}"""))!!.glucose)
        val iPhone = ActivityLog.decodeAnyGlucose(JSONObject("""{"timestamp":"2026-09-20T08:00:00Z","glucose":118}"""))!!
        assertEquals(start, iPhone.timestamp)
        assertEquals(118, iPhone.glucose)
    }

    @Test fun readsIPhoneInterventions() {
        val i = ActivityLog.decodeAnyIntervention(JSONObject("""
            {"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","sessionStart":"2026-09-20T08:00:00Z",
             "timestamp":"2026-09-20T08:20:00Z","kind":"carbohydrates","amount":20,"source":"garmin"}
        """))!!
        assertEquals("6f9619ff-8b86-d011-b42d-00c04fc964ff", i.id)
        assertEquals(start, i.sessionStart)
        assertEquals(start + 1200, i.timestamp)
        assertEquals(Intervention.Kind.CARBOHYDRATES, i.kind)
        assertEquals(Intervention.Source.GARMIN, i.source)
    }

    @Test fun skipsRowsItCannotRead() {
        assertNull(ActivityLog.decodeAnySample(JSONObject("""{"heartRate":120}""")))
        assertNull(ActivityLog.decodeAnyIntervention(JSONObject("""{"kind":"coffee","sessionStart":1,"ts":2}""")))
        // No amount, zero or text: skipped instead of becoming NaN.
        assertNull(ActivityLog.decodeAnyIntervention(JSONObject("""{"kind":"carbohydrates","sessionStart":1,"ts":2}""")))
        assertNull(ActivityLog.decodeAnyIntervention(JSONObject("""{"kind":"insulin","sessionStart":1,"ts":2,"amount":0}""")))
        assertNull(ActivityLog.decodeAnyIntervention(JSONObject("""{"kind":"insulin","sessionStart":1,"ts":2,"amount":"x"}""")))
        assertNull(ActivityLog.decodeAnyGlucose(JSONObject("""{"ts":1,"sg":0}""")))
    }
}
