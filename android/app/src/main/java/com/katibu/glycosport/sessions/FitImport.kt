package com.katibu.glycosport.sessions

import java.io.ByteArrayInputStream
import java.util.zip.ZipInputStream
import kotlin.math.abs
import kotlin.math.sqrt

/** Port of ios/App/Glycosport/FitImport.swift. Times are epoch seconds. */
data class FitActivity(
    val start: Long?,
    val elapsedSeconds: Double?,
    val sport: Int?,
    val rrIntervalsMs: List<Double>,
)

class FitException(message: String) : Exception(message)

/**
 * Minimal reader of the Garmin FIT protocol. Only session (18), record (20)
 * and hrv (78) messages are interpreted; everything else is skipped.
 */
object FitFile {
    /** FIT timestamps count seconds from 1989-12-31 00:00:00 UTC. */
    const val EPOCH_OFFSET = 631_065_600L

    private class Field(val number: Int, val size: Int, val baseType: Int)
    private class Definition(val global: Int, val bigEndian: Boolean, val fields: List<Field>, val developerBytes: Int)

    fun parse(bytes: ByteArray): FitActivity {
        if (bytes.size < 14 || String(bytes, 8, 4, Charsets.US_ASCII) != ".FIT") throw FitException("not a FIT file")
        val headerSize = bytes[0].u()
        val dataSize = bytes[4].u() or (bytes[5].u() shl 8) or (bytes[6].u() shl 16) or (bytes[7].u() shl 24)
        if (headerSize < 12 || bytes.size < headerSize + dataSize) throw FitException("truncated")
        val end = headerSize + dataSize
        var index = headerSize
        val definitions = HashMap<Int, Definition>()
        var start: Long? = null
        var elapsed: Double? = null
        var sport: Int? = null
        var firstRecord: Long? = null
        val rr = ArrayList<Double>()

        fun read(count: Int): Int {
            if (index + count > end) throw FitException("truncated")
            val at = index
            index += count
            return at
        }

        fun readMessage(definition: Definition): Map<Int, List<Long>> {
            val values = HashMap<Int, List<Long>>()
            for (field in definition.fields) {
                val at = read(field.size)
                val width = baseWidth(field.baseType)
                if (width == 0 || field.size % width != 0) continue
                values[field.number] = (0 until field.size step width).mapNotNull { offset ->
                    var value = 0L
                    for (i in 0 until width) {
                        val byte = bytes[at + offset + if (definition.bigEndian) i else width - 1 - i].u().toLong()
                        value = (value shl 8) or byte
                    }
                    value.takeIf { it != invalid(width) }
                }
            }
            read(definition.developerBytes)
            return values
        }

        while (index < end) {
            val header = bytes[read(1)].u()
            if (header and 0x80 != 0) {
                // Compressed timestamp header: data message of local type 0-3.
                readMessage(definitions[(header shr 5) and 0x03] ?: throw FitException("undefined message"))
                continue
            }
            val local = header and 0x0F
            if (header and 0x40 != 0) {
                read(1)
                val bigEndian = bytes[read(1)].u() == 1
                val at = read(2)
                val global = if (bigEndian) (bytes[at].u() shl 8) or bytes[at + 1].u() else (bytes[at + 1].u() shl 8) or bytes[at].u()
                val count = bytes[read(1)].u()
                val fields = (0 until count).map {
                    val f = read(3)
                    Field(bytes[f].u(), bytes[f + 1].u(), bytes[f + 2].u())
                }
                var developerBytes = 0
                if (header and 0x20 != 0) {
                    repeat(bytes[read(1)].u()) { developerBytes += bytes[read(3) + 1].u() }
                }
                definitions[local] = Definition(global, bigEndian, fields, developerBytes)
            } else {
                val definition = definitions[local] ?: throw FitException("undefined message")
                val values = readMessage(definition)
                when (definition.global) {
                    18 -> {
                        values[2]?.firstOrNull()?.let { start = it + EPOCH_OFFSET }
                        values[7]?.firstOrNull()?.let { elapsed = it / 1000.0 }
                        values[5]?.firstOrNull()?.let { sport = it.toInt() }
                    }
                    20 -> if (firstRecord == null) values[253]?.firstOrNull()?.let { firstRecord = it + EPOCH_OFFSET }
                    78 -> values[0]?.let { list -> rr += list.map { it.toDouble() } }
                }
            }
        }
        return FitActivity(start ?: firstRecord, elapsed, sport, rr)
    }

    /** Accepts a .fit file or a .zip (Garmin Connect's "Export original"). */
    fun activity(bytes: ByteArray): FitActivity {
        if (bytes.size > 4 && bytes[0] == 0x50.toByte() && bytes[1] == 0x4B.toByte() && bytes[2] == 0x03.toByte() && bytes[3] == 0x04.toByte()) {
            ZipInputStream(ByteArrayInputStream(bytes)).use { zip ->
                while (true) {
                    val entry = zip.nextEntry ?: break
                    if (entry.name.lowercase().endsWith(".fit")) return parse(zip.readBytes())
                }
            }
            throw FitException("no .fit file in the archive")
        }
        return parse(bytes)
    }

    private fun baseWidth(baseType: Int): Int = when (baseType and 0x1F) {
        0x00, 0x01, 0x02, 0x0A, 0x0D -> 1
        0x03, 0x04, 0x0B -> 2
        0x05, 0x06, 0x0C, 0x08 -> 4
        else -> 0
    }

    private fun invalid(width: Int): Long = when (width) {
        1 -> 0xFF
        2 -> 0xFFFF
        else -> 0xFFFF_FFFFL
    }

    private fun Byte.u() = toInt() and 0xFF
}

/** RMSSD from R-R intervals, with the same artefact filter as the iPhone. */
object HrvCalculator {
    data class SessionValues(val initial: Double?, val final: Double?, val average: Double?, val beats: Int)

    private const val WINDOW_MS = 5 * 60 * 1000.0
    private const val MINIMUM_BEATS = 20

    fun clean(rr: List<Double>): List<Double> {
        val result = ArrayList<Double>()
        for (value in rr) {
            if (value < 300 || value > 2000) continue
            val last = result.lastOrNull()
            if (last != null && abs(value - last) > last * 0.2) continue
            result += value
        }
        return result
    }

    fun rmssd(rr: List<Double>): Double? {
        if (rr.size < 2) return null
        val squares = rr.zipWithNext { a, b -> (b - a) * (b - a) }
        return sqrt(squares.average())
    }

    /** Initial = first 5 min, final = last 5 min, average = mean of 5-minute windows. */
    fun sessionValues(raw: List<Double>): SessionValues {
        val rr = clean(raw)
        val windows = mutableListOf(mutableListOf<Double>())
        var elapsed = 0.0
        for (value in rr) {
            if (elapsed >= WINDOW_MS * windows.size) windows += mutableListOf<Double>()
            windows.last() += value
            elapsed += value
        }
        val usable = windows.filter { it.size >= MINIMUM_BEATS }.mapNotNull(::rmssd)
        val tail = ArrayList<Double>()
        var tailTime = 0.0
        for (value in rr.asReversed()) {
            if (tailTime >= WINDOW_MS) break
            tail.add(0, value)
            tailTime += value
        }
        return SessionValues(
            initial = windows.first().takeIf { it.size >= MINIMUM_BEATS }?.let(::rmssd),
            final = tail.takeIf { it.size >= MINIMUM_BEATS }?.let(::rmssd),
            average = usable.takeIf { it.isNotEmpty() }?.average(),
            beats = rr.size,
        )
    }
}
