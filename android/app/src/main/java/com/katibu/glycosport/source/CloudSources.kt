package com.katibu.glycosport.source

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import com.katibu.glycosport.core.FreshnessPolicy
import com.katibu.glycosport.core.GlucoseReading
import com.katibu.glycosport.core.Preferences
import com.katibu.glycosport.core.t
import com.katibu.glycosport.garmin.GarminBridge
import com.katibu.glycosport.sessions.ActivityLog
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.security.KeyStore
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * The glucose sources the user can pick, as on the iPhone. MiniMed Mobile is read from its
 * notification on this phone; LibreLinkUp and Dexcom Share are the CGM makers' follower clouds,
 * unofficial and kept as small as possible: they can stop working whenever the maker changes them.
 */
enum class SourceKind(val key: String, val title: String) {
    MINIMED("minimed", "MiniMed Mobile"), LIBRE_LINK_UP("librelinkup", "LibreLinkUp"), DEXCOM_SHARE("dexcomshare", "Dexcom Share");

    companion object {
        fun of(key: String?) = entries.firstOrNull { it.key == key } ?: MINIMED
    }
}

enum class CloudStatus { DISCONNECTED, VERIFYING, CONNECTED, EXPIRED }

class CloudError(val kind: Kind, message: String? = null) : Exception(message) {
    enum class Kind { AUTH, UNAVAILABLE, NO_READING, INVALID }
}

/** The account and what the last sign-in returned (so a watch request does not log in again). */
data class CloudAccount(
    val username: String,
    val password: String,
    val region: String,
    val host: String? = null,
    val token: String? = null,
    val expires: Long? = null,
    val accountId: String? = null,
    val patientId: String? = null,
) {
    fun json(): String = JSONObject().apply {
        put("username", username); put("password", password); put("region", region)
        host?.let { put("host", it) }; token?.let { put("token", it) }; expires?.let { put("expires", it) }
        accountId?.let { put("accountId", it) }; patientId?.let { put("patientId", it) }
    }.toString()

    companion object {
        fun from(json: String): CloudAccount = JSONObject(json).let {
            CloudAccount(
                it.getString("username"), it.getString("password"), it.getString("region"),
                it.optString("host").ifEmpty { null }, it.optString("token").ifEmpty { null },
                if (it.has("expires")) it.getLong("expires") else null,
                it.optString("accountId").ifEmpty { null }, it.optString("patientId").ifEmpty { null },
            )
        }
    }
}

/** The account, encrypted with a key that never leaves this phone's Android Keystore. */
private class AccountStore(context: Context, private val alias: String) {
    private val prefs = context.getSharedPreferences("cloud-accounts", Context.MODE_PRIVATE)

    fun read(): CloudAccount? = runCatching {
        val stored = prefs.getString(alias, null) ?: return null
        val (iv, data) = stored.split(":").map { Base64.decode(it, Base64.NO_WRAP) }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, iv)) }
        CloudAccount.from(String(cipher.doFinal(data), Charsets.UTF_8))
    }.getOrNull()

    fun save(account: CloudAccount?) {
        if (account == null) return prefs.edit().remove(alias).apply()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()) }
        val data = cipher.doFinal(account.json().toByteArray(Charsets.UTF_8))
        prefs.edit().putString(alias, Base64.encodeToString(cipher.iv, Base64.NO_WRAP) + ":" + Base64.encodeToString(data, Base64.NO_WRAP)).apply()
    }

    private fun key(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keyStore.getKey(alias, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }
}

/** A reading with its history: what a cloud read returns. */
data class CloudSnapshot(val reading: GlucoseReading, val history: List<GlucoseReading>)

/** What both follower clouds share: the stored account, the status, sign-in and the back-off. */
abstract class CloudSource(context: Context, alias: String) {
    private val store = AccountStore(context, alias)
    private val _status = MutableStateFlow(CloudStatus.DISCONNECTED)
    private val _error = MutableStateFlow<String?>(null)
    private val _account = MutableStateFlow(store.read())
    val status: StateFlow<CloudStatus> = _status.asStateFlow()
    val error: StateFlow<String?> = _error.asStateFlow()
    val account: StateFlow<CloudAccount?> = _account.asStateFlow()
    private val lock = Mutex()
    private var blockedUntil = 0L
    private var lastRead: Pair<Long, CloudSnapshot>? = null

    init { _status.value = if (_account.value == null) CloudStatus.DISCONNECTED else CloudStatus.CONNECTED }

    private fun keep(account: CloudAccount?) { _account.value = account; store.save(account) }

    /** Checks the account by reading once; only an account that works is kept. */
    suspend fun signIn(username: String, password: String, region: String): Boolean {
        val previous = _account.value
        _status.value = CloudStatus.VERIFYING
        keep(CloudAccount(username.trim(), password, region))
        lastRead = null
        return runCatching { latest() }.fold(
            onSuccess = { _error.value = null; true },
            onFailure = {
                keep(previous)
                _status.value = if (previous == null) CloudStatus.DISCONNECTED else CloudStatus.CONNECTED
                _error.value = message(it)
                false
            },
        )
    }

    fun disconnect() { keep(null); lastRead = null; _status.value = CloudStatus.DISCONNECTED; _error.value = null }

    /** The latest snapshot; one read a minute at most, as the iPhone answers from memory. */
    suspend fun latest(): CloudSnapshot = lock.withLock {
        val now = System.currentTimeMillis()
        lastRead?.let { (at, snapshot) -> if (now - at < 60_000) return snapshot }
        var account = _account.value ?: throw CloudError(CloudError.Kind.AUTH).also { _status.value = CloudStatus.DISCONNECTED }
        if (blockedUntil > now) throw CloudError(CloudError.Kind.UNAVAILABLE)
        val snapshot = try {
            fetch(account).also { (_, updated) -> account = updated }.first
        } catch (e: CloudError) {
            if (e.kind != CloudError.Kind.AUTH) throw e
            // The ticket was refused: sign in again once with the stored password.
            try {
                fetch(account.copy(token = null)).also { (_, updated) -> account = updated }.first
            } catch (again: CloudError) {
                if (again.kind == CloudError.Kind.AUTH) _status.value = CloudStatus.EXPIRED
                throw again
            }
        }
        keep(account)
        _status.value = CloudStatus.CONNECTED
        _error.value = null
        lastRead = now to snapshot
        snapshot
    }

    /** One read; returns the snapshot and the account with its new ticket. */
    protected abstract suspend fun fetch(account: CloudAccount): Pair<CloudSnapshot, CloudAccount>

    protected suspend fun http(url: String, method: String = "GET", headers: Map<String, String> = emptyMap(), body: String? = null): String =
        withContext(Dispatchers.IO) {
            val connection = URL(url).openConnection() as HttpURLConnection
            try {
                connection.requestMethod = method
                connection.connectTimeout = 20_000
                connection.readTimeout = 20_000
                headers.forEach(connection::setRequestProperty)
                if (body != null) {
                    connection.doOutput = true
                    connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
                }
                when (val code = connection.responseCode) {
                    in 200..299 -> connection.inputStream.bufferedReader().use { it.readText() }
                    401, 403 -> throw CloudError(CloudError.Kind.AUTH)
                    429 -> {
                        val wait = connection.getHeaderField("Retry-After")?.toLongOrNull() ?: (15 * 60)
                        blockedUntil = System.currentTimeMillis() + wait * 1000
                        throw CloudError(CloudError.Kind.UNAVAILABLE)
                    }
                    else -> throw httpError(code)
                }
            } finally {
                connection.disconnect()
            }
        }

    protected open fun httpError(code: Int) = CloudError(CloudError.Kind.UNAVAILABLE, "HTTP $code")

    fun message(error: Throwable): String = when ((error as? CloudError)?.kind) {
        CloudError.Kind.AUTH -> t("Usuari o contrasenya incorrectes.", "Usuario o contraseña incorrectos.", "Wrong username or password.")
        CloudError.Kind.NO_READING -> t("El compte funciona, però encara no hi ha cap lectura del sensor.", "La cuenta funciona, pero todavía no hay ninguna lectura del sensor.", "The account works, but there is no sensor reading yet.")
        CloudError.Kind.INVALID -> error.message ?: t("Resposta no vàlida.", "Respuesta no válida.", "Invalid answer.")
        CloudError.Kind.UNAVAILABLE -> t("El servei no respon o ha limitat les consultes. Torna-ho a provar d’aquí a uns minuts.", "El servicio no responde o ha limitado las consultas. Vuelve a intentarlo dentro de unos minutos.", "The service is not answering or has limited requests. Try again in a few minutes.")
        null -> t("No s’ha pogut connectar.", "No se ha podido conectar.", "Could not connect.")
    }
}

/**
 * FreeStyle Libre 2/3 through LibreLinkUp, with the follower account the patient invited. Requests
 * follow the open clients that work today: product and version headers, SHA-256 user id as Account-Id.
 */
class LibreLinkUpSource(context: Context) : CloudSource(context, "glycosport-librelinkup") {
    override suspend fun fetch(account: CloudAccount): Pair<CloudSnapshot, CloudAccount> {
        var current = account
        if (current.token == null || (current.expires ?: 0) < System.currentTimeMillis() / 1000) current = login(current)
        if (current.patientId == null) {
            val patient = LibreLinkUpParser.firstPatientId(http(url(current, "/llu/connections"), headers = headers(current)))
                ?: throw CloudError(CloudError.Kind.INVALID, t(
                    "Aquest compte de LibreLinkUp no segueix cap persona. Accepta la invitació a l’app LibreLinkUp.",
                    "Esta cuenta de LibreLinkUp no sigue a nadie. Acepta la invitación en la app LibreLinkUp.",
                    "This LibreLinkUp account follows no one. Accept the invitation in the LibreLinkUp app."))
            current = current.copy(patientId = patient)
        }
        val graph = http(url(current, "/llu/connections/${current.patientId}/graph"), headers = headers(current))
        return LibreLinkUpParser.snapshot(graph, System.currentTimeMillis() / 1000) to current
    }

    private suspend fun login(account: CloudAccount): CloudAccount {
        var host = account.host ?: "api-${account.region}.libreview.io"
        repeat(2) {   // the first answer can be a redirect to the account's region
            val body = JSONObject().put("email", account.username).put("password", account.password).toString()
            when (val result = LibreLinkUpParser.login(http("https://$host/llu/auth/login", "POST", headers(null), body))) {
                is LibreLinkUpParser.Login.Redirect -> host = "api-${result.region}.libreview.io"
                is LibreLinkUpParser.Login.Ticket -> return account.copy(
                    host = host, token = result.token, expires = result.expires, accountId = LibreLinkUpParser.accountId(result.userId))
            }
        }
        throw CloudError(CloudError.Kind.UNAVAILABLE)
    }

    private fun url(account: CloudAccount, path: String) = "https://${account.host ?: "api-eu.libreview.io"}$path"

    private fun headers(account: CloudAccount?): Map<String, String> = buildMap {
        put("Accept", "application/json")
        put("Content-Type", "application/json;charset=UTF-8")
        put("product", "llu.android")
        put("version", APP_VERSION)
        if (account?.token != null && account.accountId != null) {
            put("Authorization", "Bearer ${account.token}")
            put("Account-Id", account.accountId)
        }
    }

    companion object {
        /** shortcut: the app version Abbott expects changes now and then; raise it when sign-in fails with 403. */
        const val APP_VERSION = "4.16.0"
    }
}

object LibreLinkUpParser {
    sealed interface Login {
        data class Redirect(val region: String) : Login
        data class Ticket(val token: String, val expires: Long, val userId: String) : Login
    }

    fun login(text: String): Login {
        val root = JSONObject(text)
        val data = root.optJSONObject("data")
        if (data?.optBoolean("redirect") == true && data.optString("region").isNotEmpty()) return Login.Redirect(data.getString("region").lowercase())
        if (root.optInt("status", -1) == 4) throw CloudError(CloudError.Kind.INVALID, t(
            "Obre l’app LibreLinkUp i accepta les condicions que t’hi demana; després torna-ho a provar.",
            "Abre la app LibreLinkUp y acepta las condiciones que te pide; después vuelve a intentarlo.",
            "Open the LibreLinkUp app and accept the terms it asks for, then try again."))
        val ticket = data?.optJSONObject("authTicket")
        val userId = data?.optJSONObject("user")?.optString("id").orEmpty()
        if (root.optInt("status", -1) != 0 || ticket == null || ticket.optString("token").isEmpty() || userId.isEmpty()) throw CloudError(CloudError.Kind.AUTH)
        return Login.Ticket(ticket.getString("token"), ticket.getLong("expires"), userId)
    }

    fun accountId(userId: String): String = MessageDigest.getInstance("SHA-256").digest(userId.toByteArray()).joinToString("") { "%02x".format(it) }

    fun firstPatientId(text: String): String? = JSONObject(text).optJSONArray("data")?.optJSONObject(0)?.optString("patientId")?.ifEmpty { null }

    /** The current measurement plus about 12 h of history; FactoryTimestamp is UTC. */
    fun snapshot(text: String, now: Long): CloudSnapshot {
        val data = JSONObject(text).optJSONObject("data") ?: throw CloudError(CloudError.Kind.INVALID)
        val current = data.optJSONObject("connection")?.optJSONObject("glucoseMeasurement")
        val latest = current?.let(::sample) ?: throw CloudError(CloudError.Kind.NO_READING)
        val trend = when (current.optInt("TrendArrow")) {
            1 -> GlucoseReading.Trend.DOWN
            2 -> GlucoseReading.Trend.DOWN_RIGHT
            3 -> GlucoseReading.Trend.FLAT
            4 -> GlucoseReading.Trend.UP_RIGHT
            5 -> GlucoseReading.Trend.UP
            else -> GlucoseReading.Trend.UNKNOWN
        }
        val graph = data.optJSONArray("graphData") ?: JSONArray()
        val history = (0 until graph.length()).mapNotNull { graph.optJSONObject(it)?.let(::sample) } + latest
        return CloudSnapshot(
            sensorReading(latest.first, latest.second, trend, now),
            history.sortedBy { it.first }.map { sensorReading(it.first, it.second, GlucoseReading.Trend.UNKNOWN, now) },
        )
    }

    private fun sample(item: JSONObject): Pair<Long, Int>? {
        val value = item.optDouble("ValueInMgPerDl", 0.0)
        val stamp = item.optString("FactoryTimestamp")
        if (value <= 0 || stamp.isEmpty()) return null
        val date = runCatching {
            SimpleDateFormat("M/d/yyyy h:mm:ss a", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }.parse(stamp)
        }.getOrNull() ?: return null
        return date.time / 1000 to Math.round(value).toInt()
    }
}

/** Dexcom G6/G7/ONE+ through Dexcom Share, with the patient's own account (not a follower's). */
class DexcomShareSource(context: Context) : CloudSource(context, "glycosport-dexcomshare") {
    override suspend fun fetch(account: CloudAccount): Pair<CloudSnapshot, CloudAccount> {
        val base = when (account.region) {
            "us" -> "https://share2.dexcom.com/ShareWebServices/Services/"
            "jp" -> "https://share.dexcom.jp/ShareWebServices/Services/"
            else -> "https://shareous1.dexcom.com/ShareWebServices/Services/"
        }
        val application = if (account.region == "jp") "d8665ade-9673-4e27-9ff6-92db4ce13d13" else "d89443d2-327c-4a6f-89e5-496bbb0317db"
        var current = account
        if (current.token == null) {
            val accountId = post(base + "General/AuthenticatePublisherAccount",
                JSONObject().put("accountName", account.username).put("password", account.password).put("applicationId", application))
            val session = post(base + "General/LoginPublisherAccountById",
                JSONObject().put("accountId", accountId).put("password", account.password).put("applicationId", application))
            if (session == "00000000-0000-0000-0000-000000000000") throw CloudError(CloudError.Kind.AUTH)
            current = current.copy(token = session)
        }
        val values = http(base + "Publisher/ReadPublisherLatestGlucoseValues?sessionId=${current.token}&minutes=1440&maxCount=288", "POST",
            mapOf("Accept" to "application/json", "Content-Type" to "application/json"), "")
        return DexcomShareParser.snapshot(values, System.currentTimeMillis() / 1000) to current
    }

    /** Share answers errors (a dead session, a wrong password) with a 500 and a JSON code. */
    override fun httpError(code: Int) = if (code == 500) CloudError(CloudError.Kind.AUTH) else super.httpError(code)

    private suspend fun post(url: String, body: JSONObject): String =
        http(url, "POST", mapOf("Accept" to "application/json", "Content-Type" to "application/json"), body.toString()).trim().removeSurrounding("\"")
}

object DexcomShareParser {
    private val names = listOf("None", "DoubleUp", "SingleUp", "FortyFiveUp", "Flat", "FortyFiveDown", "SingleDown", "DoubleDown")

    /** Newest first; "WT" is "Date(1761470100000)", milliseconds since 1970 (UTC). */
    fun snapshot(text: String, now: Long): CloudSnapshot {
        val list = JSONArray(text)
        val readings = (0 until list.length()).mapNotNull { index ->
            val item = list.optJSONObject(index) ?: return@mapNotNull null
            val value = item.optInt("Value")
            val time = date(item.optString("WT").ifEmpty { item.optString("DT") })
            if (value <= 0 || time == null) null else Triple(time, value, item.opt("Trend"))
        }
        val latest = readings.maxByOrNull { it.first } ?: throw CloudError(CloudError.Kind.NO_READING)
        val name = (latest.third as? String) ?: (latest.third as? Number)?.toInt()?.let { names.getOrNull(it) }
        val trend = when (name) {
            "DoubleUp" -> GlucoseReading.Trend.DOUBLE_UP
            "SingleUp" -> GlucoseReading.Trend.UP
            "FortyFiveUp" -> GlucoseReading.Trend.UP_RIGHT
            "Flat" -> GlucoseReading.Trend.FLAT
            "FortyFiveDown" -> GlucoseReading.Trend.DOWN_RIGHT
            "SingleDown" -> GlucoseReading.Trend.DOWN
            "DoubleDown" -> GlucoseReading.Trend.DOUBLE_DOWN
            else -> GlucoseReading.Trend.UNKNOWN
        }
        return CloudSnapshot(
            sensorReading(latest.first, latest.second, trend, now),
            readings.sortedBy { it.first }.map { sensorReading(it.first, it.second, GlucoseReading.Trend.UNKNOWN, now) },
        )
    }

    fun date(stamp: String): Long? = Regex("""\((\d+)""").find(stamp)?.groupValues?.get(1)?.toLongOrNull()?.div(1000)
}

/**
 * The sensor's own time is the reading's time. A reading from the future (a wrong clock or time
 * zone) is refused rather than shown as fresh.
 */
private fun sensorReading(time: Long, mgdl: Int, trend: GlucoseReading.Trend, now: Long): GlucoseReading {
    if (time > now + FreshnessPolicy.CLOCK_SKEW_SECONDS) throw CloudError(CloudError.Kind.INVALID, "horaLecturaFutura: ${time - now}s")
    return GlucoseReading(mgdl, GlucoseReading.Unit.MGDL, trend, minOf(time, now), now)
}

/** The chosen cloud source, read when the watch asks and while the app is open. */
object CloudSync {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    @Volatile private var libre: LibreLinkUpSource? = null
    @Volatile private var dexcom: DexcomShareSource? = null

    fun libreLinkUp(context: Context) = libre ?: synchronized(this) { libre ?: LibreLinkUpSource(context.applicationContext).also { libre = it } }
    fun dexcomShare(context: Context) = dexcom ?: synchronized(this) { dexcom ?: DexcomShareSource(context.applicationContext).also { dexcom = it } }

    fun source(context: Context): CloudSource? = when (Preferences.get(context).source.value) {
        SourceKind.LIBRE_LINK_UP -> libreLinkUp(context)
        SourceKind.DEXCOM_SHARE -> dexcomShare(context)
        SourceKind.MINIMED -> null
    }

    /**
     * Reads the cloud once and hands the reading on like any other source. A watch request passes
     * [answer], which then sends what the phone has; otherwise a new reading goes out on auto-send.
     */
    fun refresh(context: Context, answer: (() -> Unit)? = null) {
        val source = source(context) ?: return answer?.invoke() ?: Unit
        scope.launch {
            runCatching { source.latest() }.onSuccess { snapshot ->
                ActivityLog.get(context).recordGlucose(snapshot.history)
                val isNew = ReadingRepository.get(context).offer(snapshot.reading)
                if (answer == null && isNew && Preferences.get(context).garminAutoSend.value) GarminBridge.get(context).send(snapshot.reading)
            }
            answer?.invoke()
        }
    }
}
