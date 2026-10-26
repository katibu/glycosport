package com.katibu.glycosport.core

import android.content.Context
import com.katibu.glycosport.source.SourceKind
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** User settings, the same ones as the iPhone's Ajustos. */
class Preferences private constructor(context: Context) {
    private val store = context.getSharedPreferences("settings", Context.MODE_PRIVATE)

    private val _language = MutableStateFlow(store.getString(LANGUAGE, "system") ?: "system")
    private val _unit = MutableStateFlow(store.getString(UNIT, "auto") ?: "auto")
    private val _low = MutableStateFlow(store.getInt(LOW, DEFAULT_LOW))
    private val _high = MutableStateFlow(store.getInt(HIGH, DEFAULT_HIGH))
    private val _autoSend = MutableStateFlow(store.getBoolean(AUTO_SEND, true))
    private val _alias = MutableStateFlow(store.getString(ALIAS, "") ?: "")
    private val _source = MutableStateFlow(SourceKind.of(store.getString(SOURCE, null)))

    /** "system", "ca", "es" or "en". */
    val language: StateFlow<String> = _language.asStateFlow()
    /** "auto" (as MiniMed Mobile shows it), "mgdl" or "mmol". */
    val unit: StateFlow<String> = _unit.asStateFlow()
    val targetLow: StateFlow<Int> = _low.asStateFlow()
    val targetHigh: StateFlow<Int> = _high.asStateFlow()
    val garminAutoSend: StateFlow<Boolean> = _autoSend.asStateFlow()
    val alias: StateFlow<String> = _alias.asStateFlow()
    /** Where the glucose comes from: MiniMed Mobile on this phone, or a CGM follower cloud. */
    val source: StateFlow<SourceKind> = _source.asStateFlow()

    fun setLanguage(value: String) = save(LANGUAGE, value).also { _language.value = value; AppLanguage.current = value }
    fun setUnit(value: String) = save(UNIT, value).also { _unit.value = value }
    fun setTargetLow(value: Int) = store.edit().putInt(LOW, value).apply().also { _low.value = value }
    fun setTargetHigh(value: Int) = store.edit().putInt(HIGH, value).apply().also { _high.value = value }
    fun setGarminAutoSend(value: Boolean) = store.edit().putBoolean(AUTO_SEND, value).apply().also { _autoSend.value = value }
    fun setAlias(value: String) = save(ALIAS, value).also { _alias.value = value }
    fun setSource(value: SourceKind) = save(SOURCE, value.key).also { _source.value = value }

    /** Applies the chosen unit ("auto" keeps what the notification showed). */
    fun displayed(reading: GlucoseReading): GlucoseReading = when (_unit.value) {
        "mgdl" -> reading.copy(unit = GlucoseReading.Unit.MGDL)
        "mmol" -> reading.copy(unit = GlucoseReading.Unit.MMOL)
        else -> reading
    }

    private fun save(key: String, value: String) = store.edit().putString(key, value).apply()

    /** How many old sessions there were when the user chose to keep them: ask again only when more appear. */
    var cleanupKeptCount: Int
        get() = store.getInt(CLEANUP_KEPT, 0)
        set(value) = store.edit().putInt(CLEANUP_KEPT, value).apply()

    companion object {
        private const val LANGUAGE = "app.language"
        private const val UNIT = "display.unit"
        private const val LOW = "chart.targetLow"
        private const val HIGH = "chart.targetHigh"
        private const val AUTO_SEND = "garmin.autoSend"
        private const val ALIAS = "profile.alias"
        private const val SOURCE = "glucose.source"
        private const val CLEANUP_KEPT = "sessions.cleanupKeptCount"
        const val DEFAULT_LOW = 70
        const val DEFAULT_HIGH = 180

        @Volatile private var instance: Preferences? = null

        fun get(context: Context): Preferences =
            instance ?: synchronized(this) {
                instance ?: Preferences(context.applicationContext).also {
                    instance = it
                    AppLanguage.current = it.language.value
                }
            }
    }
}

/** Language used by [t]; follows the app setting, else the phone. */
object AppLanguage {
    @Volatile var current: String = "system"

    fun resolved(): String {
        if (current != "system") return current
        return when (java.util.Locale.getDefault().language) {
            "ca" -> "ca"
            "es" -> "es"
            else -> "en"
        }
    }
}

/** Dates and times follow the app language chosen in Settings, not only the phone's. */
fun appLocale(): java.util.Locale {
    val system = java.util.Locale.getDefault()
    return when (AppLanguage.resolved()) {
        system.language -> system
        "ca" -> java.util.Locale.forLanguageTag("ca-ES")
        "es" -> java.util.Locale.forLanguageTag("es-ES")
        else -> java.util.Locale.UK
    }
}

/** Catalan, Spanish or English, as on the iPhone. */
fun t(ca: String, es: String, en: String): String = when (AppLanguage.resolved()) {
    "ca" -> ca
    "es" -> es
    else -> en
}
