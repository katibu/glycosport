package com.katibu.glycosport

import com.katibu.glycosport.core.FreshnessPolicy
import com.katibu.glycosport.core.GarminPayload
import com.katibu.glycosport.core.GlucoseReading
import com.katibu.glycosport.core.GlucoseReading.Trend
import com.katibu.glycosport.core.GlucoseReading.Unit
import com.katibu.glycosport.core.ReadingFreshness
import com.katibu.glycosport.source.MiniMedNotificationParser
import com.katibu.glycosport.source.NotificationSnapshot
import com.katibu.glycosport.source.ParseResult
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Formats are fictitious until a real MiniMed Mobile notification is observed (ADR-008). */
class MiniMedNotificationParserTest {
    private val now = 1_800_000_000L
    private val eu = "com.medtronic.diabetes.minimedmobile.eu"

    private fun snapshot(
        text: String?,
        title: String? = "MiniMed Mobile",
        postTime: Long = now * 1000,
        whenTime: Long = 0,
        packageName: String = eu,
        bigText: String? = null,
    ) = NotificationSnapshot(packageName, postTime, whenTime, title, text, bigText, null, null)

    private fun reading(result: ParseResult): GlucoseReading {
        assertTrue("Expected a reading, got $result", result is ParseResult.Reading)
        return (result as ParseResult.Reading).reading
    }

    @Test fun mgdlWithUnitAndTrend() {
        val r = reading(MiniMedNotificationParser.parse(snapshot("112 mg/dL ↘"), now))
        assertEquals(112, r.glucoseMgdl)
        assertEquals(Unit.MGDL, r.unit)
        assertEquals(Trend.DOWN_RIGHT, r.trend)
    }

    @Test fun mmolIsConvertedAndStoredAsMgdl() {
        val r = reading(MiniMedNotificationParser.parse(snapshot("6,2 mmol/L ↑"), now))
        assertEquals(112, r.glucoseMgdl)
        assertEquals(Unit.MMOL, r.unit)
        assertEquals("6.2", r.displayValue)
        assertEquals(Trend.UP, r.trend)
    }

    @Test fun otherNumbersWithUnitsAreIgnored() {
        val r = reading(MiniMedNotificationParser.parse(snapshot("Insulina activa 1.2 U · 118"), now))
        assertEquals(118, r.glucoseMgdl)
    }

    @Test fun theSameNumberRepeatedAcrossFieldsIsOneReading() {
        val r = reading(MiniMedNotificationParser.parse(snapshot("112 →", bigText = "112 →"), now))
        assertEquals(112, r.glucoseMgdl)
    }

    @Test fun ambiguousNumbersAreRejected() {
        val result = MiniMedNotificationParser.parse(snapshot("118 · 124"), now)
        assertTrue(result is ParseResult.NotAReading)
    }

    @Test fun noNumberOutOfRangeAndOtherAppsAreNotReadings() {
        assertTrue(MiniMedNotificationParser.parse(snapshot("Escalfament del sensor"), now) is ParseResult.NotAReading)
        assertTrue(MiniMedNotificationParser.parse(snapshot("25 mg/dL"), now) is ParseResult.NotAReading)
        assertTrue(MiniMedNotificationParser.parse(snapshot("112 mg/dL", packageName = "com.other"), now) is ParseResult.NotAReading)
        assertTrue(MiniMedNotificationParser.parse(snapshot(null, title = null), now) is ParseResult.NotAReading)
    }

    @Test fun alertNumbersFollowedByAWordAreNotGlucose() {
        for (alert in listOf("Sensor signal lost 20 min", "Calibrate in 45 min", "Sensor expires in 6 hours", "Reservoir 50 units"))
            assertTrue(alert, MiniMedNotificationParser.parse(snapshot(alert), now) is ParseResult.NotAReading)
    }

    @Test fun plausibleWhenIsTheReadingTimeOtherwisePostTime() {
        val post = now * 1000
        assertEquals(post - 300_000, MiniMedNotificationParser.sourceTime(snapshot("x", postTime = post, whenTime = post - 300_000)))
        assertEquals(post, MiniMedNotificationParser.sourceTime(snapshot("x", postTime = post, whenTime = post - 3_600_000)))
        assertEquals(post, MiniMedNotificationParser.sourceTime(snapshot("x", postTime = post, whenTime = post + 600_000)))
        assertEquals(post, MiniMedNotificationParser.sourceTime(snapshot("x", postTime = post, whenTime = 0)))
    }

    @Test fun readingPostedInTheFutureIsRejected() {
        val result = MiniMedNotificationParser.parse(snapshot("112 mg/dL", postTime = (now + 600) * 1000), now)
        assertTrue(result is ParseResult.NotAReading)
    }

    @Test fun maskedShapeHidesDigits() {
        val shape = MiniMedNotificationParser.maskedShape(snapshot("112 mg/dL ↘"))
        assertEquals("title=MiniMed Mobile | text=### mg/dL ↘", shape)
        assertFalse(shape.contains("112"))
    }

    @Test fun freshnessMatchesIphoneAndWatch() {
        assertEquals(ReadingFreshness.RECENT, FreshnessPolicy.classify(now - 600, now))
        assertEquals(ReadingFreshness.DELAYED, FreshnessPolicy.classify(now - 601, now))
        assertEquals(ReadingFreshness.STALE, FreshnessPolicy.classify(now - 901, now))
        assertEquals(ReadingFreshness.INVALID, FreshnessPolicy.classify(now + 180, now))
    }

    @Test fun garminPayloadUses32BitTimestamps() {
        val r = GlucoseReading(112, Unit.MGDL, Trend.FLAT, now - 60, now)
        val payload = GarminPayload.build(r, now, "ca")
        assertTrue(payload["ts"] is Int)
        assertTrue(payload["received"] is Int)
        assertEquals(112, payload["sg"])
        assertEquals("flat", payload["trend"])
        assertEquals("ok", payload["status"])
        assertEquals(70, payload["rl"])
        assertEquals(180, payload["rh"])
        assertEquals(1, payload["v"])
    }
}
