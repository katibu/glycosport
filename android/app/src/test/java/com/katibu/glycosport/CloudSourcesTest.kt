package com.katibu.glycosport

import com.katibu.glycosport.core.GlucoseReading
import com.katibu.glycosport.source.CloudError
import com.katibu.glycosport.source.DexcomShareParser
import com.katibu.glycosport.source.LibreLinkUpParser
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

/** Same answers as ios/Tests/GlycosportTests/CloudSourceTests.swift; values are made up. */
class CloudSourcesTest {
    @Test fun libreLinkUpLoginFollowsRegionThenReturnsTicket() {
        assertEquals(LibreLinkUpParser.Login.Redirect("de"), LibreLinkUpParser.login("""{"status":0,"data":{"redirect":true,"region":"DE"}}"""))
        assertEquals(
            LibreLinkUpParser.Login.Ticket("t0k", 1_900_000_000, "abc-123"),
            LibreLinkUpParser.login("""{"status":0,"data":{"user":{"id":"abc-123"},"authTicket":{"token":"t0k","expires":1900000000,"duration":15552000000}}}"""),
        )
        // Account-Id is the SHA-256 of the user id, in lowercase hex.
        assertEquals("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", LibreLinkUpParser.accountId("abc"))
    }

    @Test fun libreLinkUpWrongPasswordAndPendingTermsAreTold() {
        assertEquals(CloudError.Kind.AUTH, assertThrows(CloudError::class.java) {
            LibreLinkUpParser.login("""{"status":2,"error":{"message":"notAuthenticated"}}""")
        }.kind)
        assertEquals(CloudError.Kind.INVALID, assertThrows(CloudError::class.java) {
            LibreLinkUpParser.login("""{"status":4,"data":{"step":{"type":"tou"}}}""")
        }.kind)
    }

    @Test fun libreLinkUpGraphKeepsSensorTimeTrendAndHistory() {
        val snapshot = LibreLinkUpParser.snapshot("""{"status":0,"data":{
            "connection":{"glucoseMeasurement":{"ValueInMgPerDl":142,"TrendArrow":4,"FactoryTimestamp":"10/26/2025 10:00:00 AM","Timestamp":"10/26/2025 11:00:00 AM"}},
            "graphData":[{"ValueInMgPerDl":120,"FactoryTimestamp":"10/26/2025 9:50:00 AM"},{"ValueInMgPerDl":131,"FactoryTimestamp":"10/26/2025 9:55:00 AM"}]}}""",
            now = 1_761_473_000)
        assertEquals(142, snapshot.reading.glucoseMgdl)
        assertEquals(GlucoseReading.Trend.UP_RIGHT, snapshot.reading.trend)
        // FactoryTimestamp is UTC; the local "Timestamp" would make it an hour newer.
        assertEquals(1_761_472_800L, snapshot.reading.sourceTimestamp)
        assertEquals(listOf(120, 131, 142), snapshot.history.map { it.glucoseMgdl })
    }

    @Test fun libreLinkUpWithoutMeasurementIsNoSensorReading() {
        assertEquals(CloudError.Kind.NO_READING, assertThrows(CloudError::class.java) {
            LibreLinkUpParser.snapshot("""{"status":0,"data":{"connection":{"glucoseMeasurement":{"ValueInMgPerDl":0}},"graphData":[]}}""", 1_761_473_000)
        }.kind)
    }

    @Test fun dexcomShareTakesNewestReadingAndBothTrendForms() {
        val snapshot = DexcomShareParser.snapshot("""[
            {"WT":"Date(1761472800000)","ST":"Date(1761472800000)","DT":"Date(1761472800000+0100)","Value":118,"Trend":"FortyFiveDown"},
            {"WT":"Date(1761472500000)","ST":"Date(1761472500000)","DT":"Date(1761472500000+0100)","Value":124,"Trend":4}]""",
            now = 1_761_473_000)
        assertEquals(118, snapshot.reading.glucoseMgdl)
        assertEquals(GlucoseReading.Trend.DOWN_RIGHT, snapshot.reading.trend)
        assertEquals(1_761_472_800L, snapshot.reading.sourceTimestamp)
        assertEquals(listOf(124, 118), snapshot.history.map { it.glucoseMgdl })
        assertEquals(CloudError.Kind.NO_READING, assertThrows(CloudError::class.java) { DexcomShareParser.snapshot("[]", 1_761_473_000) }.kind)
    }

    /** A reading from the future (a wrong clock or time zone) is refused, never shown as fresh. */
    @Test fun cloudReadingFromTheFutureIsRefused() {
        assertEquals(CloudError.Kind.INVALID, assertThrows(CloudError::class.java) {
            DexcomShareParser.snapshot("""[{"WT":"Date(1761472800000)","Value":118,"Trend":"Flat"}]""", 1_761_472_800 - 3600)
        }.kind)
    }
}
