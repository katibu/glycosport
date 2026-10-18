package com.katibu.glycosport.sessions

import android.content.Context
import com.katibu.glycosport.core.GlucoseReading
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.time.ZonedDateTime
import java.util.Locale
import kotlin.math.abs

/**
 * Sessions from Garmin Data Field telemetry, kept only on this phone. Port of
 * the iPhone's ActivityLog: same grouping, glucose association, entries,
 * names, deletion and export.
 */
class ActivityLog private constructor(context: Context) {
    private val directory = File(context.filesDir, "sessions").apply { mkdirs() }

    private val _samples = MutableStateFlow(load("samples.json", ::decodeSample))
    private val _glucose = MutableStateFlow(GlucoseBuckets.deduplicated(load("glucose.json", ::decodeGlucose)))
    private val _interventions = MutableStateFlow(load("interventions.json", ::decodeIntervention).sortedBy { it.timestamp })
    private val names = loadNames().toMutableMap()
    private val archives = loadArchives().toMutableMap()
    private val hrvArchives = loadHrv().toMutableMap()
    private val _summaries = MutableStateFlow<List<ActivitySummary>>(emptyList())
    private var groupsByStart: Map<Long, List<ActivitySample>> = emptyMap()
    private var fiveMinuteGlucose: List<StoredGlucose> = emptyList()

    val summaries: StateFlow<List<ActivitySummary>> = _summaries.asStateFlow()
    val interventions: StateFlow<List<Intervention>> = _interventions.asStateFlow()

    init { rebuild() }

    fun recentSummaries(now: Long = System.currentTimeMillis() / 1000) =
        _summaries.value.filter { it.startedAt >= now - 48 * 3600 }

    fun samplesFor(summary: ActivitySummary): List<ActivitySample> = groupsByStart[summary.startedAt] ?: emptyList()

    fun endDate(summary: ActivitySummary): Long = samplesFor(summary).maxOfOrNull { it.timestamp } ?: summary.startedAt

    fun glucoseDuring(summary: ActivitySummary): List<StoredGlucose> {
        val samples = samplesFor(summary)
        val first = samples.firstOrNull() ?: return emptyList()
        val start = first.startTimestamp ?: first.timestamp
        val end = samples.last().timestamp
        return glucoseFor(summary).filter { it.timestamp in start..end }
    }

    fun glucoseAfter(summary: ActivitySummary): List<StoredGlucose> {
        val end = samplesFor(summary).lastOrNull()?.timestamp ?: return emptyList()
        return glucoseFor(summary).filter { it.timestamp > end && it.timestamp <= end + 3600 }
    }

    fun interventionsFor(summary: ActivitySummary) =
        _interventions.value.filter { abs(it.sessionStart - summary.startedAt) < 120 }.sortedBy { it.timestamp }

    /** Glucose read from MiniMed Mobile, for sessions and their following hour. */
    @Synchronized
    fun recordGlucose(readings: List<GlucoseReading>) {
        if (readings.isEmpty()) return
        val cutoff = System.currentTimeMillis() / 1000 - 30L * 24 * 3600
        val merged = GlucoseBuckets.deduplicated(_glucose.value + readings.map { StoredGlucose(it.sourceTimestamp, it.glucoseMgdl) })
        _glucose.value = merged.filter { it.timestamp >= cutoff }
        save("glucose.json", _glucose.value, ::encodeGlucose)
        archiveGlucose(merged)
        rebuild()
    }

    /** "activity" message from the Data Field (same keys as on iOS). */
    @Synchronized
    fun append(payload: Map<*, *>, latest: GlucoseReading?) {
        val timestamp = long(payload["ts"]) ?: return
        val state = int(payload["state"]) ?: return
        val elapsed = long(payload["elapsed"]) ?: return
        val fresh = latest?.takeIf { abs(timestamp - it.sourceTimestamp) <= 10 * 60 }
        val sample = ActivitySample(
            timestamp = timestamp, startTimestamp = long(payload["start"]), timerState = state, elapsedMilliseconds = elapsed,
            sport = int(payload["sport"]), subSport = int(payload["sub"]),
            heartRate = int(payload["hr"]), averageHeartRate = int(payload["ahr"]), heartRateZone = int(payload["zone"]),
            power = int(payload["pwr"]), averagePower = int(payload["apwr"]), speed = double(payload["spd"]),
            cadence = int(payload["cad"]), distance = double(payload["dist"]), calories = int(payload["cal"]),
            altitude = double(payload["alt"]), totalAscent = double(payload["asc"]), temperature = double(payload["temp"]),
            latitude = double(payload["lat"]), longitude = double(payload["lon"]),
            glucose = fresh?.glucoseMgdl, glucoseTimestamp = fresh?.sourceTimestamp, hrvRMSSD = double(payload["hrv"]),
        )
        val current = _samples.value
        _samples.value = if (current.lastOrNull()?.id == sample.id) current.dropLast(1) + sample else current + sample
        save("samples.json", _samples.value, ::encodeSample)
        rebuild()
        archiveGlucose(_glucose.value)
    }

    /** "intervention" message: a quick CH/insulin entry made on the watch. */
    @Synchronized
    fun addGarminIntervention(payload: Map<*, *>) {
        val timestamp = long(payload["ts"]) ?: return
        val kind = Intervention.Kind.fromWire(payload["kind"] as? String) ?: return
        val amount = double(payload["amount"])?.takeIf { it > 0 } ?: return
        val explicitStart = long(payload["start"])
        val summary = explicitStart?.let { start -> _summaries.value.firstOrNull { abs(it.startedAt - start) < 120 } }
            ?: _summaries.value.firstOrNull { timestamp >= it.startedAt - SessionGrouper.PRE_START_SECONDS && timestamp <= endDate(it) + 3600 }
        // No session yet and no start sent: keep the entry at its own time rather than lose it.
        val sessionStart = summary?.startedAt ?: explicitStart ?: timestamp
        val duplicate = _interventions.value.any {
            it.source == Intervention.Source.GARMIN && it.kind == kind && abs(it.timestamp - timestamp) < 2
        }
        if (duplicate) return
        setInterventions(_interventions.value + Intervention(sessionStart = sessionStart, timestamp = timestamp, kind = kind, amount = amount, source = Intervention.Source.GARMIN))
    }

    @Synchronized
    fun addIntervention(summary: ActivitySummary, timestamp: Long, kind: Intervention.Kind, amount: Double) {
        if (amount <= 0) return
        setInterventions(_interventions.value + Intervention(sessionStart = summary.startedAt, timestamp = timestamp, kind = kind, amount = amount))
    }

    @Synchronized
    fun deleteIntervention(intervention: Intervention) = setInterventions(_interventions.value.filterNot { it.id == intervention.id })

    data class SessionImportResult(val sessionsInFile: Int, val newSessions: Int, val newInterventions: Int)

    /**
     * Merges a full JSON export, from this app or from the iPhone app (ISO dates,
     * long field names). Nothing already stored is overwritten.
     */
    @Synchronized
    fun importJson(text: String): SessionImportResult {
        val root = JSONObject(text)
        require(root.has("activitySamples") || root.has("sessions")) { "not a Glycosport export" }
        val before = _summaries.value.map { it.startedAt }.toSet()

        val incoming = root.optJSONArray("activitySamples").objects().mapNotNull(::decodeAnySample)
        val byId = LinkedHashMap<String, ActivitySample>()
        _samples.value.forEach { byId[it.id] = it }
        incoming.forEach { byId.putIfAbsent(it.id, it) }
        _samples.value = byId.values.sortedBy { it.timestamp }
        save("samples.json", _samples.value, ::encodeSample)
        rebuild()

        // Session glucose goes to the long-term archive; recent glucose also to the 30-day cache.
        val glucose = GlucoseBuckets.deduplicated(root.optJSONArray("glucoseSamples").objects().mapNotNull(::decodeAnyGlucose))
        archiveGlucose(glucose)
        val cutoff = System.currentTimeMillis() / 1000 - 30L * 24 * 3600
        val recent = glucose.filter { it.timestamp >= cutoff }
        if (recent.isNotEmpty()) {
            _glucose.value = GlucoseBuckets.deduplicated(recent + _glucose.value).filter { it.timestamp >= cutoff }
            save("glucose.json", _glucose.value, ::encodeGlucose)
        }

        val known = _interventions.value.map { it.id }.toSet()
        val newInterventions = root.optJSONArray("interventions").objects().mapNotNull(::decodeAnyIntervention).filter { candidate ->
            candidate.id !in known && _interventions.value.none {
                abs(it.timestamp - candidate.timestamp) < 1 && it.kind == candidate.kind && abs(it.amount - candidate.amount) < 0.05
            }
        }
        if (newInterventions.isNotEmpty()) setInterventions(_interventions.value + newInterventions)

        rebuild()
        val sessions = root.optJSONArray("sessions").objects()
        for (session in sessions) {
            val start = session.optString("startedAt").let { runCatching { Instant.parse(it).epochSecond }.getOrNull() } ?: continue
            val summary = _summaries.value.firstOrNull { abs(it.startedAt - start) < 1 } ?: continue
            val name = session.optString("name")
            // A name different from the one the app derives was a custom name.
            if (names[summary.startedAt] == null && name.isNotBlank() && name != summary.activityName) names[summary.startedAt] = name
            val hrv = HrvValues(
                session.optDoubleOrNull("initialHRV"), session.optDoubleOrNull("finalHRV"), session.optDoubleOrNull("averageHRV"), 0,
            )
            if (hrvArchives[summary.startedAt] == null && (hrv.initial != null || hrv.final != null || hrv.average != null)) {
                hrvArchives[summary.startedAt] = hrv
            }
        }
        saveNames(); saveHrv()
        rebuild()
        return SessionImportResult(sessions.size, (_summaries.value.map { it.startedAt }.toSet() - before).size, newInterventions.size)
    }

    @Synchronized
    fun rename(summary: ActivitySummary, name: String) {
        val normalized = name.trim()
        if (normalized.isEmpty()) names.remove(summary.startedAt) else names[summary.startedAt] = normalized
        saveNames()
        rebuild()
    }

    @Synchronized
    fun delete(summary: ActivitySummary) {
        val ids = samplesFor(summary).map { it.id }.toSet()
        _samples.value = _samples.value.filterNot { it.id in ids }
        save("samples.json", _samples.value, ::encodeSample)
        names.remove(summary.startedAt); saveNames()
        archives.remove(summary.startedAt); saveArchives()
        if (hrvArchives.remove(summary.startedAt) != null) saveHrv()
        setInterventions(_interventions.value.filterNot { abs(it.sessionStart - summary.startedAt) < 120 })
        rebuild()
    }

    fun sessionsOlderThanThreeMonths(now: ZonedDateTime = ZonedDateTime.now()): List<ActivitySummary> {
        val cutoff = now.minusMonths(3).toEpochSecond()
        return _summaries.value.filter { it.startedAt < cutoff }
    }

    /** All old sessions in one pass: one write per file and one rebuild, not one per session. */
    @Synchronized
    fun deleteSessionsOlderThanThreeMonths() {
        val old = sessionsOlderThanThreeMonths()
        if (old.isEmpty()) return
        val starts = old.map { it.startedAt }
        val ids = old.flatMap { samplesFor(it) }.map { it.id }.toSet()
        _samples.value = _samples.value.filterNot { it.id in ids }
        save("samples.json", _samples.value, ::encodeSample)
        starts.forEach { names.remove(it); archives.remove(it); hrvArchives.remove(it) }
        saveNames(); saveArchives(); saveHrv()
        setInterventions(_interventions.value.filterNot { entry -> starts.any { abs(entry.sessionStart - it) < 120 } })
        rebuild()
    }

    @Synchronized
    fun csv(): String {
        val header = "record_type,session_name,session_start,session_end,hrv_initial_rmssd_ms,hrv_final_rmssd_ms,hrv_average_rmssd_ms,timestamp,elapsed_minutes,sport,subsport,classification,heart_rate,heart_rate_zone,power,speed,distance,calories,altitude,total_ascent,temperature,latitude,longitude,glucose,glucose_timestamp,temporary_target_remaining_minutes,event_type,event_amount,event_unit,event_source"
        val rows = _summaries.value.flatMap { summary ->
            val sessionGlucose = glucoseDuring(summary)
            val end = endDate(summary)
            SessionGrouper.exportableSamples(samplesFor(summary)).map { sample ->
                val recovered = sessionGlucose.minByOrNull { abs(it.timestamp - sample.timestamp) }
                    ?.takeIf { abs(it.timestamp - sample.timestamp) <= 300 }
                listOf(
                    "activity_sample", cell(summary.activityName), iso(summary.startedAt), iso(end),
                    opt(summary.initialHRV), opt(summary.finalHRV), opt(summary.averageHRV), iso(sample.timestamp),
                    String.format(Locale.ROOT, "%.2f", sample.elapsedMilliseconds / 60_000.0),
                    opt(sample.sport), opt(sample.subSport), summary.classification.wire,
                    opt(sample.heartRate), opt(sample.heartRateZone), opt(sample.power), opt(sample.speed), opt(sample.distance),
                    opt(sample.calories), opt(sample.altitude), opt(sample.totalAscent), opt(sample.temperature),
                    opt(sample.latitude), opt(sample.longitude), opt(recovered?.glucose ?: sample.glucose),
                    (recovered?.timestamp ?: sample.glucoseTimestamp)?.let(::iso) ?: "", opt(sample.temporaryTargetMinutes), "", "", "", "",
                ).joinToString(",")
            }
        }
        val events = _summaries.value.flatMap { summary ->
            val end = endDate(summary)
            interventionsFor(summary).map { event ->
                listOf(
                    "intervention", cell(summary.activityName), iso(summary.startedAt), iso(end),
                    opt(summary.initialHRV), opt(summary.finalHRV), opt(summary.averageHRV), iso(event.timestamp),
                    String.format(Locale.ROOT, "%.2f", (event.timestamp - summary.startedAt) / 60.0), "", "", summary.classification.wire,
                    "", "", "", "", "", "", "", "", "", "", "", "", "", "",
                    event.kind.wire, String.format(Locale.ROOT, "%.1f", event.amount), event.kind.unit, event.source.wire,
                ).joinToString(",")
            }
        }
        return (listOf(header) + rows + events).joinToString("\n")
    }

    @Synchronized
    fun json(): String = JSONObject()
        .put("version", 5)
        .put("activitySamples", JSONArray(SessionGrouper.groups(_samples.value).flatMap(SessionGrouper::exportableSamples).sortedBy { it.timestamp }.map(::encodeSample)))
        .put("glucoseSamples", JSONArray(GlucoseBuckets.deduplicated(_glucose.value + archives.values.flatten()).map(::encodeGlucose)))
        .put("sessions", JSONArray(_summaries.value.map {
            JSONObject().put("name", it.activityName).put("startedAt", iso(it.startedAt)).put("endedAt", iso(endDate(it))).put("durationMinutes", it.durationMinutes)
                .put("initialHRV", it.initialHRV).put("finalHRV", it.finalHRV).put("averageHRV", it.averageHRV)
        }))
        .put("interventions", JSONArray(_interventions.value.map(::encodeIntervention)))
        .toString(2)

    // Derived state

    private fun glucoseFor(summary: ActivitySummary): List<StoredGlucose> {
        val archived = archives[summary.startedAt].orEmpty()
        if (archived.isEmpty()) return fiveMinuteGlucose
        // Callers only read the session and the hour after it; merging the whole
        // glucose history for every session made exports slow.
        val range = summary.startedAt - 15 * 60..endDate(summary) + 75 * 60
        return GlucoseBuckets.fiveMinute(GlucoseBuckets.deduplicated(archived + _glucose.value.filter { it.timestamp in range }))
    }

    private fun rebuild() {
        val groups = SessionGrouper.groups(_samples.value)
        fiveMinuteGlucose = GlucoseBuckets.fiveMinute(_glucose.value)
        // One summary per group: the session start keys the group, the summary is the list row.
        val analysed = groups.mapNotNull { group -> ActivityAnalyzer.summary(group, fiveMinuteGlucose)?.let { it to group } }
        groupsByStart = analysed.map { (summary, group) -> summary.startedAt to group }.distinctBy { it.first }.toMap()
        _summaries.value = analysed.map { (summary, _) ->
            val hrv = hrvArchives[summary.startedAt]
            summary.copy(
                customName = names[summary.startedAt],
                initialHRV = hrv?.initial ?: summary.initialHRV,
                finalHRV = hrv?.final ?: summary.finalHRV,
                averageHRV = hrv?.average ?: summary.averageHRV,
            )
        }.sortedByDescending { it.startedAt }
    }

    /** Session glucose (with its following hour) is kept beyond the 30-day cache. */
    private fun archiveGlucose(candidates: List<StoredGlucose>) {
        if (candidates.isEmpty()) return
        val first = candidates.minOf { it.timestamp }
        val last = candidates.maxOf { it.timestamp }
        var changed = false
        for ((start, group) in groupsByStart) {
            val end = (group.lastOrNull()?.timestamp ?: continue) + 3600
            if (end < first || start > last) continue   // no reading falls in this session's window
            val matching = candidates.filter { it.timestamp in start..end }
            if (matching.isEmpty()) continue
            val merged = GlucoseBuckets.deduplicated(archives[start].orEmpty() + matching)
            if (merged != archives[start]) { archives[start] = merged; changed = true }
        }
        if (changed) saveArchives()
    }

    private fun setInterventions(list: List<Intervention>) {
        _interventions.value = list.sortedBy { it.timestamp }
        save("interventions.json", _interventions.value, ::encodeIntervention)
    }

    // Persistence (private app storage)

    private fun <T> read(name: String, empty: T, parse: (String) -> T): T = StoreFiles.read(directory, name, empty, parse)

    private fun write(name: String, text: String) = StoreFiles.write(directory, name, text)

    private fun <T> load(name: String, decode: (JSONObject) -> T): List<T> = read(name, emptyList()) { text ->
        val array = JSONArray(text)
        (0 until array.length()).map { decode(array.getJSONObject(it)) }
    }

    private fun <T> save(name: String, items: List<T>, encode: (T) -> JSONObject) =
        write(name, JSONArray(items.map(encode)).toString())

    private fun loadNames(): Map<Long, String> = read("names.json", emptyMap()) { text ->
        val json = JSONObject(text)
        json.keys().asSequence().associate { it.toLong() to json.getString(it) }
    }

    private fun saveNames() = write("names.json", JSONObject(names.mapKeys { it.key.toString() }).toString())

    private fun loadArchives(): Map<Long, List<StoredGlucose>> = read("archives.json", emptyMap()) { text ->
        val json = JSONObject(text)
        json.keys().asSequence().associate { key ->
            val array = json.getJSONArray(key)
            key.toLong() to (0 until array.length()).map { decodeGlucose(array.getJSONObject(it)) }
        }
    }

    private fun saveArchives() {
        val json = JSONObject()
        archives.forEach { (start, samples) -> json.put(start.toString(), JSONArray(samples.map(::encodeGlucose))) }
        write("archives.json", json.toString())
    }

    private fun loadHrv(): Map<Long, HrvValues> = read("hrv.json", emptyMap()) { text ->
        val json = JSONObject(text)
        json.keys().asSequence().associate { key ->
            val j = json.getJSONObject(key)
            key.toLong() to HrvValues(j.optDoubleOrNull("initial"), j.optDoubleOrNull("final"), j.optDoubleOrNull("average"), j.optInt("beats"))
        }
    }

    private fun saveHrv() {
        val json = JSONObject()
        hrvArchives.forEach { (start, v) ->
            json.put(start.toString(), JSONObject().put("initial", v.initial).put("final", v.final).put("average", v.average).put("beats", v.beats))
        }
        write("hrv.json", json.toString())
    }

    companion object {
        @Volatile private var instance: ActivityLog? = null

        fun get(context: Context): ActivityLog =
            instance ?: synchronized(this) { instance ?: ActivityLog(context.applicationContext).also { instance = it } }

        private fun iso(seconds: Long) = Instant.ofEpochSecond(seconds).toString()
        private fun opt(value: Any?) = value?.toString() ?: ""
        private fun cell(value: String) = "\"" + value.replace("\"", "\"\"") + "\""

        // Connect IQ numbers arrive as Integer, Long, Float or Double.
        fun long(value: Any?): Long? = (value as? Number)?.toLong()
        fun int(value: Any?): Int? = (value as? Number)?.toInt()
        fun double(value: Any?): Double? = (value as? Number)?.toDouble()

        fun encodeSample(s: ActivitySample): JSONObject = JSONObject().apply {
            put("ts", s.timestamp); put("start", s.startTimestamp); put("state", s.timerState); put("elapsed", s.elapsedMilliseconds)
            put("sport", s.sport); put("sub", s.subSport); put("hr", s.heartRate); put("ahr", s.averageHeartRate); put("zone", s.heartRateZone)
            put("pwr", s.power); put("apwr", s.averagePower); put("spd", s.speed); put("cad", s.cadence); put("dist", s.distance)
            put("cal", s.calories); put("alt", s.altitude); put("asc", s.totalAscent); put("temp", s.temperature)
            put("lat", s.latitude); put("lon", s.longitude); put("sg", s.glucose); put("sgts", s.glucoseTimestamp)
            put("tt", s.temporaryTargetMinutes); put("hrv", s.hrvRMSSD)
        }

        fun decodeSample(j: JSONObject) = ActivitySample(
            timestamp = j.getLong("ts"), startTimestamp = j.optLongOrNull("start"), timerState = j.getInt("state"), elapsedMilliseconds = j.getLong("elapsed"),
            sport = j.optIntOrNull("sport"), subSport = j.optIntOrNull("sub"), heartRate = j.optIntOrNull("hr"), averageHeartRate = j.optIntOrNull("ahr"),
            heartRateZone = j.optIntOrNull("zone"), power = j.optIntOrNull("pwr"), averagePower = j.optIntOrNull("apwr"), speed = j.optDoubleOrNull("spd"),
            cadence = j.optIntOrNull("cad"), distance = j.optDoubleOrNull("dist"), calories = j.optIntOrNull("cal"), altitude = j.optDoubleOrNull("alt"),
            totalAscent = j.optDoubleOrNull("asc"), temperature = j.optDoubleOrNull("temp"), latitude = j.optDoubleOrNull("lat"),
            longitude = j.optDoubleOrNull("lon"), glucose = j.optIntOrNull("sg"), glucoseTimestamp = j.optLongOrNull("sgts"),
            temporaryTargetMinutes = j.optIntOrNull("tt"), hrvRMSSD = j.optDoubleOrNull("hrv"),
        )

        private fun JSONArray?.objects(): List<JSONObject> =
            if (this == null) emptyList() else (0 until length()).mapNotNull { optJSONObject(it) }

        private fun JSONObject.epoch(key: String): Long? {
            if (isNull(key)) return null
            return when (val value = opt(key)) {
                is Number -> value.toLong()
                is String -> runCatching { Instant.parse(value).epochSecond }.getOrNull()
                else -> null
            }
        }

        /** Android export ("ts", short keys) or iPhone export (ISO "timestamp", long keys). */
        fun decodeAnySample(j: JSONObject): ActivitySample? {
            if (j.has("ts")) return runCatching { decodeSample(j) }.getOrNull()
            val timestamp = j.epoch("timestamp") ?: return null
            return ActivitySample(
                timestamp = timestamp, startTimestamp = j.epoch("startTimestamp"), timerState = j.optInt("timerState"),
                elapsedMilliseconds = j.optLong("elapsedMilliseconds"),
                sport = j.optIntOrNull("sport"), subSport = j.optIntOrNull("subSport"), heartRate = j.optIntOrNull("heartRate"),
                averageHeartRate = j.optIntOrNull("averageHeartRate"), heartRateZone = j.optIntOrNull("heartRateZone"),
                power = j.optIntOrNull("power"), averagePower = j.optIntOrNull("averagePower"), speed = j.optDoubleOrNull("speed"),
                cadence = j.optIntOrNull("cadence"), distance = j.optDoubleOrNull("distance"), calories = j.optIntOrNull("calories"),
                altitude = j.optDoubleOrNull("altitude"), totalAscent = j.optDoubleOrNull("totalAscent"),
                temperature = j.optDoubleOrNull("temperature"), latitude = j.optDoubleOrNull("latitude"),
                longitude = j.optDoubleOrNull("longitude"), glucose = j.optIntOrNull("glucose"), glucoseTimestamp = j.epoch("glucoseTimestamp"),
                temporaryTargetMinutes = j.optIntOrNull("temporaryTargetMinutes"), hrvRMSSD = j.optDoubleOrNull("hrvRMSSD"),
            )
        }

        fun decodeAnyGlucose(j: JSONObject): StoredGlucose? {
            val timestamp = j.epoch("ts") ?: j.epoch("timestamp") ?: return null
            val value = (j.optIntOrNull("sg") ?: j.optIntOrNull("glucose"))?.takeIf { it in 20..600 } ?: return null
            return StoredGlucose(timestamp, value)
        }

        fun decodeAnyIntervention(j: JSONObject): Intervention? {
            val start = j.epoch("sessionStart") ?: return null
            val timestamp = j.epoch("ts") ?: j.epoch("timestamp") ?: return null
            val kind = Intervention.Kind.fromWire(j.optString("kind")) ?: return null
            // A missing or non-numeric amount would be NaN: it cannot be saved and crashes the session screen.
            val amount = j.optDouble("amount").takeIf { it > 0 && it.isFinite() } ?: return null
            return Intervention(
                id = j.optString("id").ifBlank { java.util.UUID.randomUUID().toString() }.lowercase(),
                sessionStart = start, timestamp = timestamp, kind = kind, amount = amount,
                source = if (j.optString("source") == "garmin") Intervention.Source.GARMIN else Intervention.Source.MANUAL,
            )
        }

        fun encodeGlucose(g: StoredGlucose): JSONObject = JSONObject().put("ts", g.timestamp).put("sg", g.glucose)
        fun decodeGlucose(j: JSONObject) = StoredGlucose(j.getLong("ts"), j.getInt("sg"))

        fun encodeIntervention(i: Intervention): JSONObject = JSONObject()
            .put("id", i.id).put("sessionStart", i.sessionStart).put("ts", i.timestamp)
            .put("kind", i.kind.wire).put("amount", i.amount).put("source", i.source.wire)

        fun decodeIntervention(j: JSONObject) = Intervention(
            id = j.getString("id"), sessionStart = j.getLong("sessionStart"), timestamp = j.getLong("ts"),
            kind = Intervention.Kind.fromWire(j.getString("kind")) ?: Intervention.Kind.CARBOHYDRATES,
            amount = j.getDouble("amount"),
            source = if (j.optString("source") == "garmin") Intervention.Source.GARMIN else Intervention.Source.MANUAL,
        )

        private fun JSONObject.optLongOrNull(key: String): Long? = if (isNull(key)) null else optLong(key)
        private fun JSONObject.optIntOrNull(key: String): Int? = if (isNull(key)) null else optInt(key)
        fun JSONObject.optDoubleOrNull(key: String): Double? = if (isNull(key)) null else optDouble(key)
    }
}

/** HRV of a session: imported earlier from a FIT file, or restored from a JSON export. */
data class HrvValues(val initial: Double?, val final: Double?, val average: Double?, val beats: Int)

/** Store files: read without losing an unreadable file, write without ever leaving half a file. */
internal object StoreFiles {
    /**
     * A file that exists but cannot be read is moved aside to `<name>.corrupt-<time>` first:
     * otherwise the next save would replace it, and with it session glucose that exists nowhere
     * else, with an almost empty file.
     */
    fun <T> read(directory: File, name: String, empty: T, parse: (String) -> T): T {
        val file = File(directory, name)
        if (!file.exists()) return empty
        return runCatching { parse(file.readText()) }.getOrElse {
            file.renameTo(File(directory, "$name.corrupt-${System.currentTimeMillis() / 1000}"))
            empty
        }
    }

    /** Write to a temporary file, then rename it over the old one. */
    fun write(directory: File, name: String, text: String) {
        val file = File(directory, name)
        val temp = File(directory, "$name.tmp")
        temp.writeText(text)
        if (!temp.renameTo(file)) {
            file.delete()
            check(temp.renameTo(file)) { "could not save $name" }
        }
    }
}
