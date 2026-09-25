package com.katibu.glycosport

import com.katibu.glycosport.sessions.FitException
import com.katibu.glycosport.sessions.FitFile
import com.katibu.glycosport.sessions.HrvCalculator
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlin.math.sqrt

/** Same cases as the iPhone's FitImportTests. */
class FitImportTest {
    private val fitStart = 1_200_000_000L

    private fun le16(v: Int) = listOf(v and 0xFF, (v shr 8) and 0xFF)
    private fun le32(v: Long) = (0 until 4).map { ((v shr (it * 8)) and 0xFF).toInt() }

    /** A synthetic activity FIT: one session message and hrv messages of 5 R-R values. */
    private fun fitFile(rr: List<Int>, elapsed: Long = 2_700): ByteArray {
        val body = (listOf(0x40, 0, 0) + le16(18) + listOf(3, 253, 4, 0x86, 2, 4, 0x86, 7, 4, 0x86)).toMutableList()
        body += listOf(0x00) + le32(fitStart + elapsed) + le32(fitStart) + le32(elapsed * 1000)
        body += listOf(0x41, 0, 0) + le16(78) + listOf(1, 0, 10, 0x84)
        for (chunk in rr.indices step 5) {
            val values = rr.subList(chunk, minOf(chunk + 5, rr.size)) + List(maxOf(0, chunk + 5 - rr.size)) { 0xFFFF }
            body += listOf(0x01) + values.flatMap(::le16)
        }
        val header = listOf(14, 0x20) + le16(2100) + le32(body.size.toLong()) + ".FIT".map { it.code } + listOf(0, 0)
        return (header + body + listOf(0, 0)).map { it.toByte() }.toByteArray()
    }

    /** 45 minutes alternating 800/810 ms: RMSSD is exactly 10 ms. */
    private val steadyRR: List<Int> = buildList {
        var total = 0
        while (total < 45 * 60 * 1000) {
            val value = if (size % 2 == 0) 800 else 810
            add(value); total += value
        }
    }

    @Test fun parsesSessionStartAndBeatToBeatIntervals() {
        val activity = FitFile.parse(fitFile(listOf(800, 810, 790)))
        assertEquals(fitStart + FitFile.EPOCH_OFFSET, activity.start)
        assertEquals(2_700.0, activity.elapsedSeconds!!, 0.0)
        assertEquals(listOf(800.0, 810.0, 790.0), activity.rrIntervalsMs)
    }

    @Test(expected = FitException::class) fun rejectsFilesThatAreNotFit() {
        FitFile.parse("not a fit file at all".toByteArray())
    }

    @Test fun rmssd() {
        assertEquals(sqrt(200.0), HrvCalculator.rmssd(listOf(800.0, 810.0, 790.0, 800.0))!!, 0.001)
        assertNull(HrvCalculator.rmssd(listOf(800.0)))
    }

    @Test fun sessionValuesUseFiveMinuteWindows() {
        val values = HrvCalculator.sessionValues(FitFile.parse(fitFile(steadyRR)).rrIntervalsMs)
        assertEquals(10.0, values.initial!!, 0.001)
        assertEquals(10.0, values.final!!, 0.001)
        assertEquals(10.0, values.average!!, 0.001)
    }

    @Test fun artefactsAreFilteredOut() {
        assertEquals(listOf(800.0, 810.0, 805.0), HrvCalculator.clean(listOf(800.0, 2500.0, 810.0, 200.0, 1200.0, 805.0)))
    }

    @Test fun tooFewBeatsGiveNoValues() {
        val values = HrvCalculator.sessionValues(listOf(800.0, 810.0, 800.0))
        assertNull(values.initial)
        assertNull(values.average)
        assertEquals(3, values.beats)
    }

    @Test fun readsFitInsideDeflatedZip() {
        val out = ByteArrayOutputStream()
        ZipOutputStream(out).use { zip ->
            zip.putNextEntry(ZipEntry("activity_123.fit")); zip.write(fitFile(listOf(800, 810, 790))); zip.closeEntry()
        }
        assertEquals(listOf(800.0, 810.0, 790.0), FitFile.activity(out.toByteArray()).rrIntervalsMs)
    }
}
