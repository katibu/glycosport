package com.katibu.glycosport.ui

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.katibu.glycosport.core.FreshnessPolicy
import com.katibu.glycosport.core.GlucoseReading
import com.katibu.glycosport.core.ReadingFreshness
import com.katibu.glycosport.garmin.GarminBridge
import com.katibu.glycosport.source.CapturedNotification
import com.katibu.glycosport.source.MiniMedNotificationListener
import com.katibu.glycosport.source.ReadingRepository
import kotlinx.coroutines.delay
import java.text.DateFormat
import java.util.Date
import java.util.Locale

/** Catalan, Spanish or English, as on the iPhone. */
fun t(ca: String, es: String, en: String): String = when (Locale.getDefault().language) {
    "ca" -> ca
    "es" -> es
    else -> en
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        GarminBridge.get(this)
        setContent { GlycosportTheme { App() } }
    }
}

private enum class Tab { NOW, SOURCE }

@Composable
private fun App() {
    var tab by remember { mutableStateOf(Tab.NOW) }
    Column(Modifier.fillMaxSize().background(Tokens.background)) {
        Box(Modifier.weight(1f).statusBarsPadding()) {
            when (tab) {
                Tab.NOW -> NowScreen()
                Tab.SOURCE -> SourceScreen()
            }
        }
        TabBar(tab) { tab = it }
    }
}

@Composable
private fun TabBar(selected: Tab, onSelect: (Tab) -> Unit) {
    Row(
        Modifier.fillMaxWidth().background(Tokens.bar).navigationBarsPadding()
            .border(width = 1.dp, color = Tokens.border, shape = RoundedCornerShape(0.dp))
    ) {
        for (tab in Tab.entries) {
            val title = if (tab == Tab.NOW) t("Ara", "Ahora", "Now") else t("Font", "Fuente", "Source")
            Box(
                Modifier.weight(1f).heightIn(min = 56.dp)
                    .clickable(role = Role.Tab) { onSelect(tab) },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    title,
                    color = if (tab == selected) Tokens.accent else Tokens.tertiaryText,
                    fontFamily = PlexSans, fontWeight = FontWeight.Medium, fontSize = 13.sp,
                )
            }
        }
    }
}

@Composable
private fun Card(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Column(
        modifier.fillMaxWidth()
            .background(Tokens.card, RoundedCornerShape(20.dp))
            .border(1.dp, Tokens.border, RoundedCornerShape(20.dp))
            .padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) { content() }
}

/** Current time, refreshed every 30 s so ages and freshness stay honest. */
@Composable
private fun rememberNow(): Long {
    var now by remember { mutableLongStateOf(System.currentTimeMillis() / 1000) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(30_000)
            now = System.currentTimeMillis() / 1000
        }
    }
    return now
}

@Composable
private fun NowScreen() {
    val context = LocalContext.current
    val reading by ReadingRepository.get(context).latest.collectAsStateWithLifecycle()
    val garminState by GarminBridge.get(context).state.collectAsStateWithLifecycle()
    val now = rememberNow()
    LazyColumn(
        Modifier.fillMaxSize().padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        item {
            Row(Modifier.fillMaxWidth().padding(top = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("Glycosport", style = androidx.compose.material3.MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
                Text(
                    t("NOMÉS LECTURA", "SOLO LECTURA", "READ ONLY"),
                    fontFamily = PlexMono, fontSize = 11.sp, color = Tokens.secondaryText,
                    modifier = Modifier.border(1.dp, Tokens.border, RoundedCornerShape(50)).padding(horizontal = 10.dp, vertical = 4.dp),
                )
            }
        }
        item {
            Card {
                val current = reading
                if (current == null) {
                    Text(
                        t("Encara no hi ha cap lectura de MiniMed Mobile.", "Todavía no hay ninguna lectura de MiniMed Mobile.", "No MiniMed Mobile reading yet."),
                        color = Tokens.secondaryText,
                    )
                } else {
                    Hero(current, now)
                }
            }
        }
        item {
            Card {
                Text(t("Camí de la dada", "Camino del dato", "Data path"), color = Tokens.secondaryText, fontSize = 15.sp)
                val access = hasNotificationAccess(context)
                StatusLine("MiniMed Mobile", if (access) t("llegint la notificació", "leyendo la notificación", "reading the notification") else t("cal permís", "falta permiso", "permission needed"), ok = access)
                StatusLine(
                    "Garmin",
                    when (garminState) {
                        GarminBridge.State.STARTING -> t("iniciant", "iniciando", "starting")
                        GarminBridge.State.READY -> t("preparat", "preparado", "ready")
                        GarminBridge.State.NO_WATCH -> t("cap rellotge connectat", "ningún reloj conectado", "no watch connected")
                        GarminBridge.State.SENT -> t("enviat", "enviado", "sent")
                        GarminBridge.State.ERROR -> t("Garmin Connect no disponible", "Garmin Connect no disponible", "Garmin Connect unavailable")
                    },
                    ok = garminState == GarminBridge.State.READY || garminState == GarminBridge.State.SENT,
                )
                Text(
                    t("Sense Internet: la lectura surt de la notificació de MiniMed Mobile en aquest telèfon i arriba al rellotge per Bluetooth.",
                        "Sin Internet: la lectura sale de la notificación de MiniMed Mobile en este teléfono y llega al reloj por Bluetooth.",
                        "No Internet needed: the reading comes from MiniMed Mobile's notification on this phone and reaches the watch over Bluetooth."),
                    color = Tokens.tertiaryText, fontSize = 13.sp,
                )
            }
        }
        item {
            Text(
                t("Informatiu. La bomba i les seves alarmes són sempre la referència. No s’ha d’utilitzar per prendre decisions terapèutiques.",
                    "Informativo. La bomba y sus alarmas son siempre la referencia. No debe utilizarse para tomar decisiones terapéuticas.",
                    "Informational. The pump and its alarms are always the reference. Do not use it to make therapy decisions."),
                color = Tokens.tertiaryText, fontSize = 12.sp, textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().padding(bottom = 24.dp),
            )
        }
    }
}

@Composable
private fun Hero(reading: GlucoseReading, now: Long) {
    val freshness = FreshnessPolicy.classify(reading.sourceTimestamp, now)
    val current = freshness == ReadingFreshness.RECENT || freshness == ReadingFreshness.DELAYED
    val ageMinutes = maxOf(0, (now - reading.sourceTimestamp) / 60)
    val label = when (freshness) {
        ReadingFreshness.RECENT -> t("Actual", "Actual", "Current")
        ReadingFreshness.DELAYED -> t("Retardada", "Retrasada", "Delayed")
        ReadingFreshness.STALE -> t("Dada antiga", "Dato antiguo", "Old reading")
        ReadingFreshness.INVALID -> t("Hora no vàlida", "Hora no válida", "Invalid time")
    }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(
            if (current) t("Glucosa del sensor", "Glucosa del sensor", "Sensor glucose") else t("Última lectura coneguda", "Última lectura conocida", "Last known reading"),
            color = Tokens.secondaryText, fontSize = 15.sp, modifier = Modifier.weight(1f),
        )
        Text(label, color = if (freshness == ReadingFreshness.RECENT) Tokens.accent else Tokens.warning, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
    }
    Row(verticalAlignment = Alignment.Bottom, modifier = Modifier.semantics {
        contentDescription = "${reading.displayValue} ${reading.unit.label}, $label"
    }) {
        Text(
            reading.displayValue,
            fontFamily = PlexCondensed, fontWeight = FontWeight.SemiBold, fontSize = 96.sp,
            color = if (current) Tokens.text else Tokens.secondaryText,
            textDecoration = if (current) null else TextDecoration.LineThrough,
        )
        Column(Modifier.padding(start = 12.dp, bottom = 14.dp)) {
            Text(if (current) reading.trend.symbol else "—", fontSize = 34.sp, fontWeight = FontWeight.SemiBold)
            Text(reading.unit.label, color = Tokens.secondaryText, fontSize = 15.sp)
        }
    }
    val time = DateFormat.getTimeInstance(DateFormat.SHORT).format(Date(reading.sourceTimestamp * 1000))
    Text(
        t("Fa $ageMinutes min · mesurada a les $time", "Hace $ageMinutes min · medida a las $time", "$ageMinutes min ago · measured at $time"),
        color = if (freshness == ReadingFreshness.RECENT) Tokens.text else Tokens.warning, fontSize = 15.sp,
    )
    FreshnessBar(now - reading.sourceTimestamp)
}

@Composable
private fun FreshnessBar(ageSeconds: Long) {
    val zone = when {
        ageSeconds <= FreshnessPolicy.RECENT_SECONDS -> 0
        ageSeconds <= FreshnessPolicy.DELAYED_SECONDS -> 1
        else -> 2
    }
    val idle = Tokens.tertiaryText.copy(alpha = 0.35f)
    Row(Modifier.fillMaxWidth().height(6.dp), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        Box(Modifier.weight(2f).fillMaxSize().background(if (zone == 0) Tokens.accent else idle, RoundedCornerShape(3.dp)))
        Box(Modifier.weight(1f).fillMaxSize().background(if (zone == 1) Tokens.warning else idle, RoundedCornerShape(3.dp)))
        Box(Modifier.weight(1f).fillMaxSize().background(if (zone == 2) Tokens.warning else idle, RoundedCornerShape(3.dp)))
    }
}

@Composable
private fun StatusLine(title: String, value: String, ok: Boolean) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.padding(end = 10.dp).height(10.dp).weight(0.04f).background(if (ok) Tokens.accent else Tokens.warning, RoundedCornerShape(50)))
        Text(title, fontSize = 15.sp, modifier = Modifier.weight(0.4f))
        Text(value, color = if (ok) Tokens.secondaryText else Tokens.warning, fontSize = 15.sp, textAlign = TextAlign.End, modifier = Modifier.weight(0.56f))
    }
}

@Composable
private fun SourceScreen() {
    val context = LocalContext.current
    val repository = ReadingRepository.get(context)
    val captures by repository.captures.collectAsStateWithLifecycle()
    var showsFullText by remember { mutableStateOf(false) }
    LazyColumn(
        Modifier.fillMaxSize().padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        item { Spacer(Modifier.height(4.dp)) }
        item {
            Card {
                Text(t("Accés a les notificacions", "Acceso a las notificaciones", "Notification access"), style = androidx.compose.material3.MaterialTheme.typography.titleMedium)
                val access = hasNotificationAccess(context)
                Text(
                    if (access) t("Concedit. Glycosport llegeix només les notificacions de MiniMed Mobile.", "Concedido. Glycosport solo lee las notificaciones de MiniMed Mobile.", "Granted. Glycosport only reads MiniMed Mobile notifications.")
                    else t("Cal permetre que Glycosport llegeixi les notificacions per obtenir la glucosa sense Internet.", "Hay que permitir que Glycosport lea las notificaciones para obtener la glucosa sin Internet.", "Allow Glycosport to read notifications to get glucose without Internet."),
                    color = if (access) Tokens.secondaryText else Tokens.warning, fontSize = 15.sp,
                )
                TextButton(onClick = {
                    context.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                }) { Text(t("Obrir els ajustos d’Android", "Abrir los ajustes de Android", "Open Android settings"), color = Tokens.accent) }
            }
        }
        item {
            Card {
                Text(t("Prova de concepte (ADR-008)", "Prueba de concepto (ADR-008)", "Proof of concept (ADR-008)"), style = androidx.compose.material3.MaterialTheme.typography.titleMedium)
                Text(
                    t("Cada notificació de MiniMed Mobile queda aquí amb el motiu pel qual s’ha acceptat o rebutjat. «Compartir forma» envia el text amb les xifres substituïdes per #.",
                        "Cada notificación de MiniMed Mobile queda aquí con el motivo por el que se ha aceptado o rechazado. «Compartir forma» envía el texto con las cifras sustituidas por #.",
                        "Each MiniMed Mobile notification is listed with why it was accepted or rejected. “Share shape” sends the text with digits replaced by #."),
                    color = Tokens.tertiaryText, fontSize = 13.sp,
                )
                Row {
                    TextButton(onClick = { showsFullText = !showsFullText }) {
                        Text(if (showsFullText) t("Amagar text", "Ocultar texto", "Hide text") else t("Mostrar text", "Mostrar texto", "Show text"), color = Tokens.accent)
                    }
                    TextButton(onClick = { shareShapes(context, captures) }, enabled = captures.isNotEmpty()) {
                        Text(t("Compartir forma", "Compartir forma", "Share shape"), color = Tokens.accent)
                    }
                    TextButton(onClick = { repository.clearCaptures() }, enabled = captures.isNotEmpty()) {
                        Text(t("Esborrar", "Borrar", "Clear"), color = Tokens.warning)
                    }
                }
                if (com.katibu.glycosport.BuildConfig.DEBUG) {
                    TextButton(onClick = { DebugNotification.post(context) }) {
                        Text(t("Notificació de prova (depuració)", "Notificación de prueba (depuración)", "Test notification (debug)"), color = Tokens.accent)
                    }
                }
            }
        }
        if (captures.isEmpty()) {
            item {
                Text(
                    t("Encara no s’ha rebut cap notificació de MiniMed Mobile.", "Todavía no se ha recibido ninguna notificación de MiniMed Mobile.", "No MiniMed Mobile notification received yet."),
                    color = Tokens.secondaryText,
                )
            }
        }
        items(captures) { capture -> CaptureRow(capture, showsFullText) }
        item { Spacer(Modifier.height(24.dp)) }
    }
}

@Composable
private fun CaptureRow(capture: CapturedNotification, showsFullText: Boolean) {
    Card {
        Row {
            Text(
                DateFormat.getDateTimeInstance(DateFormat.SHORT, DateFormat.MEDIUM).format(Date(capture.at)),
                fontSize = 13.sp, modifier = Modifier.weight(1f),
            )
            Text(capture.outcome, color = if (capture.accepted) Tokens.accent else Tokens.warning, fontSize = 13.sp)
        }
        Text(if (showsFullText) capture.text else capture.maskedShape, fontFamily = PlexMono, fontSize = 12.sp, color = Tokens.secondaryText)
    }
}

private fun shareShapes(context: Context, captures: List<CapturedNotification>) {
    val body = captures.joinToString("\n") { "${it.outcome}: ${it.maskedShape}" }
    val intent = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, body)
    context.startActivity(Intent.createChooser(intent, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}

fun hasNotificationAccess(context: Context): Boolean {
    val enabled = Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners") ?: return false
    val component = ComponentName(context, MiniMedNotificationListener::class.java).flattenToString()
    return enabled.split(':').any { it == component }
}
