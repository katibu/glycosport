package com.katibu.glycosport.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Error
import androidx.compose.material.icons.filled.Watch
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import com.katibu.glycosport.R
import com.katibu.glycosport.core.FreshnessPolicy
import com.katibu.glycosport.core.GlucoseLevel
import com.katibu.glycosport.core.GlucoseReading
import com.katibu.glycosport.core.Preferences
import com.katibu.glycosport.core.ReadingFreshness
import com.katibu.glycosport.core.appLocale
import com.katibu.glycosport.core.t
import com.katibu.glycosport.garmin.GarminBridge
import com.katibu.glycosport.source.CloudStatus
import com.katibu.glycosport.source.CloudSync
import com.katibu.glycosport.source.ReadingRepository
import com.katibu.glycosport.source.SourceKind
import kotlinx.coroutines.delay
import java.text.DateFormat
import java.util.Date

/** "Ara", the same card layout as the iPhone. */
@Composable
fun NowScreen() {
    val context = LocalContext.current
    val repository = ReadingRepository.get(context)
    val preferences = Preferences.get(context)
    val latest by repository.latest.collectAsStateWithLifecycle()
    val history by repository.history.collectAsStateWithLifecycle()
    val unit by preferences.unit.collectAsStateWithLifecycle()
    val low by preferences.targetLow.collectAsStateWithLifecycle()
    val high by preferences.targetHigh.collectAsStateWithLifecycle()
    val garmin by GarminBridge.get(context).state.collectAsStateWithLifecycle()
    val source by preferences.source.collectAsStateWithLifecycle()
    val cloudStatus = CloudSync.source(context)?.status?.collectAsStateWithLifecycle()?.value
    val now = rememberNow()
    // A cloud source has no notification to wake the app: read it every 5 min while this screen is open.
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(source, lifecycle) {
        if (source != SourceKind.MINIMED) lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) { CloudSync.refresh(context); delay(5 * 60_000L) }
        }
    }
    // Recomputed when the reading or the chosen unit changes.
    val reading = remember(latest, unit) { latest?.let { preferences.displayed(it) } }

    LazyColumn(
        Modifier.fillMaxSize().padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        item {
            // The official lockup (mark over GLYCO SPORT), as tall as the title.
            Row(Modifier.fillMaxWidth().padding(top = 12.dp), verticalAlignment = Alignment.Bottom) {
                Text(t("Ara", "Ahora", "Now"), fontFamily = PlexSans, fontWeight = FontWeight.SemiBold, fontSize = 28.sp, modifier = Modifier.weight(1f))
                Image(
                    painterResource(R.drawable.logo_lockup),
                    contentDescription = "Glycosport",
                    colorFilter = ColorFilter.tint(Tokens.brandInk),
                    modifier = Modifier.height(34.dp),
                )
            }
        }
        item {
            Instrument {
                if (reading == null) {
                    Text(
                        t("Encara no hi ha cap lectura.", "Todavía no hay ninguna lectura.", "There is no reading yet."),
                        color = Night.secondaryText,
                    )
                } else {
                    Hero(reading, now, low, high)
                }
            }
        }
        // Order, as on the iPhone: value, therapy, 24 h chart, data path.
        item {
            Card {
                TherapyRow(t("Insulina activa", "Insulina activa", "Active insulin"), "—")
                androidx.compose.foundation.layout.Box(Modifier.fillMaxWidth().height(1.dp).background(Tokens.border))
                TherapyRow(t("Objectiu temporal", "Objetivo temporal", "Temporary target"), "—")
                Text(
                    if (source == SourceKind.MINIMED) t("La notificació de MiniMed Mobile no inclou aquestes dades.",
                        "La notificación de MiniMed Mobile no incluye estos datos.",
                        "MiniMed Mobile's notification does not include these values.")
                    else t("${source.title} no inclou aquestes dades.", "${source.title} no incluye estos datos.", "${source.title} does not include these values."),
                    color = Tokens.tertiaryText, fontSize = 12.sp,
                )
            }
        }
        item {
            Card {
                Text(t("Glucosa · darreres 24 h", "Glucosa · últimas 24 h", "Glucose · last 24 h"), fontSize = 17.sp, fontWeight = FontWeight.Medium)
                GlucoseChart(history, low, high, now)
            }
        }
        item { Card { DataPath(if (source == SourceKind.MINIMED) dataPathStates(context, reading, now, garmin) else cloudPathStates(context, source, cloudStatus, reading, now, garmin)) } }
        item {
            Row(
                Modifier.fillMaxWidth().heightIn(min = 52.dp)
                    .border(1.dp, Tokens.border, RoundedCornerShape(14.dp))
                    .clickable(enabled = latest != null, role = Role.Button) { latest?.let { GarminBridge.get(context).send(it) } },
                horizontalArrangement = Arrangement.Center,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(Icons.Filled.Watch, contentDescription = null, tint = if (latest != null) Tokens.text else Tokens.tertiaryText)
                Text("  Garmin", fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = if (latest != null) Tokens.text else Tokens.tertiaryText)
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
private fun TherapyRow(title: String, value: String) {
    Row(Modifier.fillMaxWidth()) {
        Text(title, color = Tokens.secondaryText, fontSize = 15.sp, modifier = Modifier.weight(1f))
        Text(value, fontSize = 15.sp)
    }
}

@Composable
private fun Hero(reading: GlucoseReading, now: Long, low: Int, high: Int) {
    val freshness = FreshnessPolicy.classify(reading.sourceTimestamp, now)
    val current = freshness == ReadingFreshness.RECENT || freshness == ReadingFreshness.DELAYED
    val ageMinutes = maxOf(0, (now - reading.sourceTimestamp) / 60)
    val valueColor = if (!current) Night.secondaryText else when (GlucoseLevel.of(reading.glucoseMgdl, low, high)) {
        GlucoseLevel.IN_RANGE -> Color.White
        GlucoseLevel.HIGH -> Night.glucoseHigh
        GlucoseLevel.CRITICAL -> Night.glucoseCritical
    }
    val label = when (freshness) {
        ReadingFreshness.RECENT -> t("Actual", "Actual", "Current")
        ReadingFreshness.DELAYED -> t("Retardada", "Retrasada", "Delayed")
        ReadingFreshness.STALE -> t("Dada antiga", "Dato antiguo", "Old reading")
        ReadingFreshness.INVALID -> t("Hora no vàlida", "Hora no válida", "Invalid time")
    }
    val time = DateFormat.getTimeInstance(DateFormat.SHORT, appLocale()).format(Date(reading.sourceTimestamp * 1000))
    val ageText = readingAge(ageMinutes.toLong()).let { age -> t("Fa $age · mesurada a les $time", "Hace $age · medida a las $time", "$age ago · measured at $time") }
    val heading = if (current) t("Glucosa del sensor", "Glucosa del sensor", "Sensor glucose") else t("Última lectura coneguda", "Última lectura conocida", "Last known reading")
    // TalkBack reads the whole hero as one sentence; an old reading has no range or trend.
    val spoken = if (current) {
        val level = when (GlucoseLevel.of(reading.glucoseMgdl, low, high)) {
            GlucoseLevel.IN_RANGE -> t("dins la franja", "dentro de la franja", "in range")
            GlucoseLevel.HIGH -> t("per sobre de la franja", "por encima de la franja", "above range")
            GlucoseLevel.CRITICAL -> t("crítica", "crítica", "critical")
        }
        "$heading: ${reading.displayValue} ${reading.unit.label}, $level, ${trendWords(reading.trend)}. $label, $ageText"
    } else "$heading, $label: ${reading.displayValue} ${reading.unit.label}. $ageText"
    Column(Modifier.clearAndSetSemantics { contentDescription = spoken }, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                heading,
                color = Night.secondaryText, fontSize = 15.sp, modifier = Modifier.weight(1f),
            )
            Text("● $label", color = if (freshness == ReadingFreshness.RECENT) Night.accent else Night.warning, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        }
        Row(verticalAlignment = Alignment.Bottom) {
            Text(
                reading.displayValue,
                fontFamily = PlexCondensed, fontWeight = FontWeight.SemiBold, fontSize = 96.sp,
                color = valueColor,
                textDecoration = if (current) null else TextDecoration.LineThrough,
            )
            Column(Modifier.padding(start = 12.dp, bottom = 14.dp)) {
                Text(if (current) reading.trend.symbol else "—", color = valueColor, fontSize = 34.sp, fontWeight = FontWeight.SemiBold)
                Text(reading.unit.label, color = Night.secondaryText, fontSize = 15.sp)
            }
        }
        Text(
            ageText,
            color = if (freshness == ReadingFreshness.RECENT) Night.text else Night.warning, fontSize = 15.sp,
        )
        FreshnessBar(now - reading.sourceTimestamp)
    }
}

private fun trendWords(trend: GlucoseReading.Trend): String = when (trend) {
    GlucoseReading.Trend.DOUBLE_UP -> t("puja ràpid", "sube rápido", "rising fast")
    GlucoseReading.Trend.UP -> t("puja", "sube", "rising")
    GlucoseReading.Trend.UP_RIGHT -> t("puja lentament", "sube lentamente", "rising slowly")
    GlucoseReading.Trend.FLAT -> t("estable", "estable", "steady")
    GlucoseReading.Trend.DOWN_RIGHT -> t("baixa lentament", "baja lentamente", "falling slowly")
    GlucoseReading.Trend.DOWN -> t("baixa", "baja", "falling")
    GlucoseReading.Trend.DOUBLE_DOWN -> t("baixa ràpid", "baja rápido", "falling fast")
    GlucoseReading.Trend.UNKNOWN -> t("tendència desconeguda", "tendencia desconocida", "trend unknown")
}

@Composable
private fun FreshnessBar(ageSeconds: Long) {
    val zone = when {
        ageSeconds <= FreshnessPolicy.RECENT_SECONDS -> 0
        ageSeconds <= FreshnessPolicy.DELAYED_SECONDS -> 1
        else -> 2
    }
    val idle = Night.tertiaryText.copy(alpha = 0.35f)
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(Modifier.fillMaxWidth().height(6.dp), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            Box(Modifier.weight(2f).fillMaxSize().background(if (zone == 0) Night.accent else idle, RoundedCornerShape(3.dp)))
            Box(Modifier.weight(1f).fillMaxSize().background(if (zone == 1) Night.warning else idle, RoundedCornerShape(3.dp)))
            Box(Modifier.weight(1f).fillMaxSize().background(if (zone == 2) Night.warning else idle, RoundedCornerShape(3.dp)))
        }
        Row(Modifier.fillMaxWidth()) {
            Text("0", color = Night.secondaryText, fontSize = 11.sp, modifier = Modifier.weight(2f))
            Text("10 min", color = Night.secondaryText, fontSize = 11.sp, modifier = Modifier.weight(1f))
            Text("15 min", color = Night.secondaryText, fontSize = 11.sp, modifier = Modifier.weight(1f))
        }
    }
}

enum class NodeState { OK, WARNING, BROKEN, UNKNOWN }

private data class PathStatus(val nodes: List<Pair<String, NodeState>>, val message: String?)

private fun dataPathStates(
    context: android.content.Context,
    reading: GlucoseReading?,
    now: Long,
    garmin: GarminBridge.State,
): PathStatus {
    val access = hasNotificationAccess(context)
    // The pump reaches MiniMed Mobile, and the phone reaches the watch, over Bluetooth.
    val bluetoothOn = (context.getSystemService(android.content.Context.BLUETOOTH_SERVICE) as? android.bluetooth.BluetoothManager)
        ?.adapter?.isEnabled == true
    val airplane = android.provider.Settings.Global.getInt(context.contentResolver, android.provider.Settings.Global.AIRPLANE_MODE_ON, 0) == 1
    val freshness = reading?.let { FreshnessPolicy.classify(it.sourceTimestamp, now) }
    val miniMed = when {
        !access -> NodeState.BROKEN
        reading == null -> NodeState.UNKNOWN
        freshness == ReadingFreshness.RECENT -> NodeState.OK
        freshness == ReadingFreshness.DELAYED -> NodeState.WARNING
        else -> NodeState.BROKEN
    }
    val pump = if (!bluetoothOn) NodeState.BROKEN else when (miniMed) {
        NodeState.OK -> NodeState.OK
        NodeState.WARNING -> NodeState.WARNING
        else -> NodeState.UNKNOWN
    }
    val watch = watchState(bluetoothOn, garmin)
    val message = when {
        !bluetoothOn -> if (airplane)
            t("Mode avió amb el Bluetooth apagat: la bomba no pot enviar lectures a MiniMed Mobile ni el telèfon al rellotge. Activa el Bluetooth (el mode avió el permet).",
                "Modo avión con el Bluetooth apagado: la bomba no puede enviar lecturas a MiniMed Mobile ni el teléfono al reloj. Activa el Bluetooth (el modo avión lo permite).",
                "Airplane mode with Bluetooth off: the pump cannot send readings to MiniMed Mobile, nor the phone to the watch. Turn Bluetooth on (airplane mode allows it).")
        else
            t("El Bluetooth està apagat: la bomba no pot enviar lectures a MiniMed Mobile ni el telèfon al rellotge. Activa'l.",
                "El Bluetooth está apagado: la bomba no puede enviar lecturas a MiniMed Mobile ni el teléfono al reloj. Actívalo.",
                "Bluetooth is off: the pump cannot send readings to MiniMed Mobile, nor the phone to the watch. Turn it on.")
        !access -> t("Cal permetre que Glycosport llegeixi les notificacions (Ajustos → Font de dades).",
            "Hay que permitir que Glycosport lea las notificaciones (Ajustes → Fuente de datos).",
            "Allow Glycosport to read notifications (Settings → Data source).")
        miniMed == NodeState.BROKEN -> t("MiniMed Mobile no publica lectures noves. Mira la bomba.",
            "MiniMed Mobile no publica lecturas nuevas. Mira la bomba.",
            "MiniMed Mobile is not posting new readings. Check the pump.")
        watch == NodeState.BROKEN -> t("Garmin Connect no està disponible en aquest telèfon.",
            "Garmin Connect no está disponible en este teléfono.",
            "Garmin Connect is not available on this phone.")
        else -> null
    }
    return PathStatus(
        listOf(
            t("Bomba", "Bomba", "Pump") to pump,
            "MiniMed Mobile" to miniMed,
            t("Telèfon", "Teléfono", "Phone") to NodeState.OK,
            "Garmin" to watch,
        ),
        message,
    )
}

private fun watchState(bluetoothOn: Boolean, garmin: GarminBridge.State) = if (!bluetoothOn) NodeState.BROKEN else when (garmin) {
    GarminBridge.State.READY, GarminBridge.State.SENT -> NodeState.OK
    GarminBridge.State.STARTING -> NodeState.WARNING
    GarminBridge.State.NO_WATCH -> NodeState.UNKNOWN
    GarminBridge.State.ERROR -> NodeState.BROKEN
}

/** Sensor → follower cloud → this phone (Internet) → Garmin (Bluetooth), as on the iPhone. */
private fun cloudPathStates(
    context: android.content.Context,
    source: SourceKind,
    status: CloudStatus?,
    reading: GlucoseReading?,
    now: Long,
    garmin: GarminBridge.State,
): PathStatus {
    val connectivity = context.getSystemService(android.net.ConnectivityManager::class.java)
    val online = connectivity?.getNetworkCapabilities(connectivity.activeNetwork)
        ?.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
    val bluetoothOn = (context.getSystemService(android.content.Context.BLUETOOTH_SERVICE) as? android.bluetooth.BluetoothManager)
        ?.adapter?.isEnabled == true
    val freshness = reading?.let { FreshnessPolicy.classify(it.sourceTimestamp, now) }
    val signedIn = status == CloudStatus.CONNECTED || status == CloudStatus.VERIFYING
    val cloud = when {
        !signedIn -> NodeState.BROKEN
        !online || reading == null -> NodeState.UNKNOWN
        freshness == ReadingFreshness.RECENT -> NodeState.OK
        freshness == ReadingFreshness.DELAYED -> NodeState.WARNING
        else -> NodeState.BROKEN
    }
    val sensor = when (cloud) {
        NodeState.OK -> NodeState.OK
        NodeState.WARNING -> NodeState.WARNING
        else -> NodeState.UNKNOWN
    }
    val watch = watchState(bluetoothOn, garmin)
    val message = when {
        !signedIn -> t("Connecta el compte de ${source.title} (Ajustos → Font de dades).",
            "Conecta la cuenta de ${source.title} (Ajustes → Fuente de datos).",
            "Connect the ${source.title} account (Settings → Data source).")
        !online -> t("Sense Internet: el telèfon no pot llegir ${source.title}.",
            "Sin Internet: el teléfono no puede leer ${source.title}.",
            "No Internet: the phone cannot read ${source.title}.")
        cloud == NodeState.BROKEN -> t("${source.title} no té lectures noves. Mira el sensor i l’app del sensor.",
            "${source.title} no tiene lecturas nuevas. Mira el sensor y la app del sensor.",
            "${source.title} has no new readings. Check the sensor and its app.")
        !bluetoothOn -> t("El Bluetooth està apagat: el telèfon no pot enviar lectures al rellotge. Activa'l.",
            "El Bluetooth está apagado: el teléfono no puede enviar lecturas al reloj. Actívalo.",
            "Bluetooth is off: the phone cannot send readings to the watch. Turn it on.")
        watch == NodeState.BROKEN -> t("Garmin Connect no està disponible en aquest telèfon.",
            "Garmin Connect no está disponible en este teléfono.",
            "Garmin Connect is not available on this phone.")
        else -> null
    }
    return PathStatus(
        listOf(
            "Sensor" to sensor,
            source.title to cloud,
            t("Telèfon", "Teléfono", "Phone") to if (online) NodeState.OK else NodeState.BROKEN,
            "Garmin" to watch,
        ),
        message,
    )
}

@Composable
private fun DataPath(status: PathStatus) {
    Text(t("Camí de la dada", "Camino del dato", "Data path"), color = Tokens.secondaryText, fontSize = 15.sp)
    Row(Modifier.fillMaxWidth()) {
        for ((title, state) in status.nodes) {
            Column(
                Modifier.weight(1f).clearAndSetSemantics {
                    contentDescription = "$title: " + when (state) {
                        NodeState.OK -> t("funciona", "funciona", "working")
                        NodeState.WARNING -> t("amb retard", "con retraso", "delayed")
                        NodeState.BROKEN -> t("interromput", "interrumpido", "interrupted")
                        NodeState.UNKNOWN -> t("sense informació", "sin información", "no information")
                    }
                },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                val (icon, tint) = when (state) {
                    NodeState.OK -> Icons.Filled.CheckCircle to Tokens.success
                    NodeState.WARNING -> Icons.Filled.Error to Tokens.warning
                    NodeState.BROKEN -> Icons.Filled.Cancel to Tokens.broken
                    NodeState.UNKNOWN -> Icons.Outlined.Circle to Tokens.unknown
                }
                Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(22.dp))
                Text(title, fontSize = 11.sp, textAlign = TextAlign.Center, color = if (state == NodeState.UNKNOWN) Tokens.secondaryText else Tokens.text)
            }
        }
    }
    status.message?.let { Text(it, color = Tokens.warning, fontSize = 13.sp) }
}

/** 24 h line with the target band, like the iPhone chart. */
@Composable
private fun GlucoseChart(history: List<GlucoseReading>, low: Int, high: Int, now: Long) {
    val start = now - 24 * 3600
    val points = history.filter { it.sourceTimestamp >= start }
    if (points.size < 2) {
        Text(
            t("Calen almenys dues lectures guardades per dibuixar la corba.", "Hacen falta al menos dos lecturas guardadas para dibujar la curva.", "At least two saved readings are needed to draw the curve."),
            color = Tokens.secondaryText, fontSize = 15.sp,
        )
        return
    }
    val maxValue = maxOf(250, points.maxOf { it.glucoseMgdl } + 20).toFloat()
    val minValue = 40f
    val values = points.map { it.glucoseMgdl }
    val inRange = values.count { it in low..high } * 100 / values.size
    val summary = t(
        "Mínim ${values.min()}, màxim ${values.max()}, darrera ${values.last()} mg/dL; $inRange % de les lectures entre $low i $high.",
        "Mínimo ${values.min()}, máximo ${values.max()}, última ${values.last()} mg/dL; $inRange % de las lecturas entre $low y $high.",
        "Minimum ${values.min()}, maximum ${values.max()}, latest ${values.last()} mg/dL; $inRange% of readings between $low and $high.",
    )
    Canvas(Modifier.fillMaxWidth().height(160.dp).semantics { contentDescription = summary }) {
        fun y(value: Float) = size.height * (1 - (value - minValue) / (maxValue - minValue))
        fun x(timestamp: Long) = size.width * ((timestamp - start).toFloat() / (24 * 3600))
        drawRect(
            color = Tokens.chartLine.copy(alpha = 0.12f),
            topLeft = Offset(0f, y(high.toFloat())),
            size = androidx.compose.ui.geometry.Size(size.width, y(low.toFloat()) - y(high.toFloat())),
        )
        val path = Path()
        points.forEachIndexed { index, reading ->
            val point = Offset(x(reading.sourceTimestamp), y(reading.glucoseMgdl.toFloat()))
            if (index == 0) path.moveTo(point.x, point.y) else path.lineTo(point.x, point.y)
        }
        drawPath(path, color = Tokens.chartLine, style = Stroke(width = 3.dp.toPx()))
    }
    Row(Modifier.fillMaxWidth()) {
        Text("−24 h", color = Tokens.secondaryText, fontSize = 11.sp, modifier = Modifier.weight(1f))
        Text("$low–$high mg/dL", color = Tokens.secondaryText, fontSize = 11.sp, modifier = Modifier.weight(1f), textAlign = TextAlign.Center)
        Text(t("ara", "ahora", "now"), color = Tokens.secondaryText, fontSize = 11.sp, modifier = Modifier.weight(1f), textAlign = TextAlign.End)
    }
}

/** "6 min", "5 h", "14 dies": an old reading after days off stays readable (same as the iPhone). */
private fun readingAge(minutes: Long): String = when {
    minutes < 120 -> "$minutes min"
    minutes < 48 * 60 -> "${minutes / 60} h"
    else -> "${minutes / (24 * 60)} " + t("dies", "días", "days")
}
