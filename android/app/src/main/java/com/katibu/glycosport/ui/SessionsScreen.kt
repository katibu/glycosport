@file:OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)

package com.katibu.glycosport.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsRun
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Restaurant
import androidx.compose.material.icons.filled.Vaccines
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.katibu.glycosport.core.Preferences
import com.katibu.glycosport.core.appLocale
import com.katibu.glycosport.core.t
import com.katibu.glycosport.sessions.ActivityLog
import com.katibu.glycosport.sessions.ActivitySummary
import com.katibu.glycosport.sessions.Intervention
import com.katibu.glycosport.sessions.InterventionAnalyzer
import com.katibu.glycosport.sessions.GlucoseResponse
import java.text.DateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.roundToInt

private sealed interface SessionsRoute {
    data object List : SessionsRoute
    data class Detail(val start: Long) : SessionsRoute
    data object Compare : SessionsRoute
}

private fun dateTime(seconds: Long) = DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT, appLocale()).format(Date(seconds * 1000))
private fun time(seconds: Long) = DateFormat.getTimeInstance(DateFormat.SHORT, appLocale()).format(Date(seconds * 1000))

/** "Sessions", as on the iPhone: last 48 h, compare, saved sessions, detail. */
@Composable
fun SessionsScreen() {
    var route by remember { mutableStateOf<SessionsRoute>(SessionsRoute.List) }
    BackHandler(enabled = route != SessionsRoute.List) { route = SessionsRoute.List }
    when (val current = route) {
        SessionsRoute.List -> SessionList(onOpen = { route = SessionsRoute.Detail(it) }, onCompare = { route = SessionsRoute.Compare })
        is SessionsRoute.Detail -> SessionDetail(current.start, onBack = { route = SessionsRoute.List })
        SessionsRoute.Compare -> Comparisons(onBack = { route = SessionsRoute.List })
    }
}

@Composable
private fun SessionList(onOpen: (Long) -> Unit, onCompare: () -> Unit) {
    val context = LocalContext.current
    val log = ActivityLog.get(context)
    val summaries by log.summaries.collectAsStateWithLifecycle()
    var visible by rememberSaveable { mutableIntStateOf(10) }
    var pendingDeletion by remember { mutableStateOf<ActivitySummary?>(null) }
    var showsCleanup by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { showsCleanup = log.sessionsOlderThanThreeMonths().isNotEmpty() }
    val importFit = rememberFitImporter()

    Column(Modifier.fillMaxSize()) {
        ScreenTitle(t("Sessions", "Sesiones", "Sessions"))
        if (summaries.isEmpty()) {
            Column(
                Modifier.fillMaxSize().padding(32.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Icon(Icons.AutoMirrored.Filled.DirectionsRun, contentDescription = null, tint = Tokens.secondaryText, modifier = Modifier.size(56.dp))
                Text(t("Encara no hi ha sessions", "Todavía no hay sesiones", "No sessions yet"), fontSize = 22.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
                Text(t("Inicia una activitat Garmin amb el Data Field Glyco.", "Inicia una actividad Garmin con el Data Field Glyco.", "Start a Garmin activity with the Glyco Data Field."),
                    color = Tokens.secondaryText, fontSize = 17.sp, textAlign = TextAlign.Center)
            }
            return@Column
        }
        val featured = log.recentSummaries().firstOrNull()
        val remaining = summaries.filter { it.startedAt != featured?.startedAt }
        LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            item {
                Section(t("Darreres 48 h", "Últimas 48 h", "Last 48 hours")) {
                    if (featured != null) {
                        SessionRow(featured, onClick = { onOpen(featured.startedAt) }, onLongClick = { pendingDeletion = featured })
                    } else {
                        FootnoteRow(t("No s’han guardat sessions les darreres 48 h.", "No se han guardado sesiones en las últimas 48 h.", "No sessions have been saved in the last 48 hours."))
                    }
                }
            }
            item {
                Column {
                Section(" ") {
                    ActionRow(t("Comparar sessions", "Comparar sesiones", "Compare sessions"), enabled = summaries.size >= 2, onClick = onCompare)
                    Divider()
                    ActionRow(t("Importar HRV d’un fitxer FIT", "Importar HRV de un archivo FIT", "Import HRV from a FIT file"), onClick = importFit)
                }
                FootnoteRow(t("Exporta l’activitat original des de Garmin Connect (.fit o .zip) i importa-la aquí: s’associa sola a la sessió que comença a la mateixa hora.",
                    "Exporta la actividad original desde Garmin Connect (.fit o .zip) e impórtala aquí: se asocia sola a la sesión que empieza a la misma hora.",
                    "Export the original activity from Garmin Connect (.fit or .zip) and import it here: it attaches to the session that starts at the same time."))
                }
            }
            item {
                Section(t("Sessions guardades", "Sesiones guardadas", "Saved sessions")) {
                    remaining.take(visible).forEachIndexed { index, summary ->
                        if (index > 0) Divider()
                        SessionRow(summary, onClick = { onOpen(summary.startedAt) }, onLongClick = { pendingDeletion = summary })
                    }
                    if (remaining.isEmpty()) FootnoteRow("—")
                    if (visible < remaining.size) {
                        Divider()
                        ActionRow(t("Mostrar més sessions", "Mostrar más sesiones", "Show more sessions")) { visible += 10 }
                    }
                    Divider()
                    FootnoteRow(t("Mantén premuda una sessió per eliminar-la.", "Mantén pulsada una sesión para eliminarla.", "Long-press a session to delete it."), Tokens.tertiaryText)
                }
            }
            item { Spacer(Modifier.height(24.dp)) }
        }
    }

    pendingDeletion?.let { summary ->
        AlertDialog(
            onDismissRequest = { pendingDeletion = null },
            title = { Text(t("Eliminar aquesta sessió?", "¿Eliminar esta sesión?", "Delete this session?")) },
            text = { Text(t("S’eliminaran de manera irreversible les dades d’aquesta sessió desades a Glycosport. L’activitat original de Garmin no s’eliminarà.",
                "Se eliminarán de forma irreversible los datos de esta sesión guardados en Glycosport. La actividad original de Garmin no se eliminará.",
                "The data saved for this session in Glycosport will be permanently deleted. The original Garmin activity will not be deleted.")) },
            confirmButton = { TextButton(onClick = { log.delete(summary); pendingDeletion = null }) { Text(t("Eliminar definitivament", "Eliminar definitivamente", "Delete permanently"), color = Tokens.warning) } },
            dismissButton = { TextButton(onClick = { pendingDeletion = null }) { Text(t("Cancel·lar", "Cancelar", "Cancel")) } },
            containerColor = Tokens.card,
        )
    }
    if (showsCleanup) {
        val count = log.sessionsOlderThanThreeMonths().size
        AlertDialog(
            onDismissRequest = { showsCleanup = false },
            title = { Text(t("Sessions de més de tres mesos", "Sesiones de más de tres meses", "Sessions older than three months")) },
            text = { Text(t("Hi ha $count sessions de més de tres mesos. Si vols conservar-ne la informació, exporta-la abans des d’Ajustos. Només s’eliminaran si ho confirmes; les activitats originals de Garmin no es modificaran.",
                "Hay $count sesiones de más de tres meses. Si quieres conservar su información, expórtala antes desde Ajustes. Solo se eliminarán si lo confirmas; las actividades originales de Garmin no se modificarán.",
                "There are $count sessions older than three months. Export them from Settings first if you want to keep the information. They will be deleted only if you confirm; the original Garmin activities are unchanged.")) },
            confirmButton = { TextButton(onClick = { log.deleteSessionsOlderThanThreeMonths(); showsCleanup = false }) { Text(t("Eliminar definitivament", "Eliminar definitivamente", "Delete permanently"), color = Tokens.warning) } },
            dismissButton = { TextButton(onClick = { showsCleanup = false }) { Text(t("Conservar", "Conservar", "Keep")) } },
            containerColor = Tokens.card,
        )
    }
}

@Composable
private fun SessionRow(summary: ActivitySummary, onClick: () -> Unit, onLongClick: () -> Unit) {
    Column(
        Modifier.fillMaxWidth().heightIn(min = 64.dp)
            .combinedClickable(role = Role.Button, onClick = onClick, onLongClick = onLongClick)
            .padding(vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(summary.activityName, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            Text("›", color = Tokens.secondaryText, fontSize = 20.sp)
        }
        Text(dateTime(summary.startedAt), color = Tokens.secondaryText, fontSize = 15.sp)
        Text(
            "${summary.durationMinutes} min · ${summary.classification.title}" + (summary.averageGlucose?.let { " · $it mg/dL" } ?: ""),
            color = Tokens.secondaryText, fontSize = 12.sp,
        )
    }
}

@Composable
private fun SessionDetail(start: Long, onBack: () -> Unit) {
    val context = LocalContext.current
    val log = ActivityLog.get(context)
    val preferences = Preferences.get(context)
    val summaries by log.summaries.collectAsStateWithLifecycle()
    val allInterventions by log.interventions.collectAsStateWithLifecycle()
    val low by preferences.targetLow.collectAsStateWithLifecycle()
    val high by preferences.targetHigh.collectAsStateWithLifecycle()
    val importFit = rememberFitImporter()
    val summary = summaries.firstOrNull { it.startedAt == start } ?: run { onBack(); return }
    val samples = log.samplesFor(summary)
    val glucose = log.glucoseDuring(summary)
    val after = log.glucoseAfter(summary)
    val interventions = allInterventions.filter { kotlin.math.abs(it.sessionStart - start) < 120 }
    var name by rememberSaveable(start) { mutableStateOf(summary.customName ?: "") }
    var entryKind by remember { mutableStateOf<Intervention.Kind?>(null) }
    var pendingDeletion by remember { mutableStateOf<Intervention?>(null) }
    var showsHrv by rememberSaveable { mutableStateOf(false) }
    val end = log.endDate(summary)

    Column(Modifier.fillMaxSize()) {
        ScreenTitle(name.trim().ifEmpty { summary.activityName }, onBack = onBack)
        LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            item {
                Section(" ") {
                    LabeledRow(t("Tipus", "Tipo", "Type"), summary.garminActivityName); Divider()
                    LabeledRow(t("Classificació", "Clasificación", "Classification"), summary.classification.title); Divider()
                    LabeledRow(t("Data i hora inicial", "Fecha y hora inicial", "Start date and time"), dateTime(summary.startedAt)); Divider()
                    LabeledRow(t("Data i hora final", "Fecha y hora final", "End date and time"), dateTime(end)); Divider()
                    LabeledRow(t("Durada", "Duración", "Duration"), "${summary.durationMinutes} min")
                }
            }
            item {
                Section(" ") {
                    NavigationRow(t("Variabilitat cardíaca (RMSSD/HRV)", "Variabilidad cardíaca (RMSSD/HRV)", "Heart-rate variability (RMSSD/HRV)"), if (showsHrv) "▾" else "") { showsHrv = !showsHrv }
                    if (showsHrv) {
                        fun hrv(value: Double?) = value?.let { "${it.roundToInt()} ms" } ?: t("No disponible", "No disponible", "Unavailable")
                        Divider(); LabeledRow(t("Nit anterior", "Noche anterior", "Previous night"), hrv(null))
                        Divider(); LabeledRow(t("Inici", "Inicio", "Start"), hrv(summary.initialHRV))
                        Divider(); LabeledRow(t("Final", "Final", "End"), hrv(summary.finalHRV))
                        Divider(); LabeledRow(t("Mitjana", "Media", "Average"), hrv(summary.averageHRV))
                        Divider()
                        ActionRow(t("Importar fitxer FIT", "Importar archivo FIT", "Import FIT file"), onClick = importFit)
                        FootnoteRow(t("L’inici (primers 5 min), el final (últims 5 min) i la mitjana es calculen amb RMSSD a partir dels intervals entre batecs del fitxer FIT de l’activitat. La dada de la nit anterior estarà disponible quan integrem l’API oficial de Garmin Connect.",
                            "El inicio (primeros 5 min), el final (últimos 5 min) y la media se calculan con RMSSD a partir de los intervalos entre latidos del archivo FIT de la actividad. El dato de la noche anterior estará disponible al integrar la API oficial de Garmin Connect.",
                            "Start (first 5 min), end (last 5 min) and average are calculated as RMSSD from the beat-to-beat intervals in the activity FIT file. Previous-night data will be available after integrating the official Garmin Connect API."))
                        Divider()
                        FootnoteRow(t("L’HRV mesurada amb RMSSD reflecteix la variació entre batecs i aporta una finestra sobre la resposta del sistema nerviós autònom. Té més valor quan s’interpreta juntament amb la glucosa, el descans i la intensitat de l’exercici.",
                            "La HRV medida mediante RMSSD refleja la variación entre latidos y aporta una ventana sobre la respuesta del sistema nervioso autónomo. Tiene más valor cuando se interpreta junto con la glucosa, el descanso y la intensidad del ejercicio.",
                            "HRV measured using RMSSD reflects beat-to-beat variation and offers a window into the autonomic nervous system response. It is most useful when interpreted alongside glucose, rest and exercise intensity."))
                        FootnoteRow(t("Valors només informatius. No serveixen per diagnosticar ni per prendre decisions mèdiques, terapèutiques o sobre dosis d’insulina.",
                            "Valores únicamente informativos. No sirven para diagnosticar ni para tomar decisiones médicas, terapéuticas o sobre dosis de insulina.",
                            "Informational values only. They must not be used for diagnosis or to make medical, treatment or insulin-dosing decisions."), Tokens.warning)
                    }
                }
            }
            item {
                Section(t("Nom de la sessió", "Nombre de la sesión", "Session name")) {
                    BasicTextField(
                        value = name, onValueChange = { name = it }, singleLine = true,
                        textStyle = TextStyle(fontFamily = PlexSans, fontSize = 17.sp, color = Tokens.text), cursorBrush = SolidColor(Tokens.accent),
                        modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(vertical = 14.dp),
                        decorationBox = { field ->
                            if (name.isEmpty()) Text(t("Nom personalitzat", "Nombre personalizado", "Custom name"), color = Tokens.tertiaryText, fontSize = 17.sp)
                            field()
                        },
                    )
                    Divider()
                    ActionRow(t("Desar nom", "Guardar nombre", "Save name"), enabled = name.trim() != (summary.customName ?: "")) { log.rename(summary, name) }
                }
            }
            item {
                Section(t("CH i insulina", "CH e insulina", "Carbohydrates and insulin")) {
                    Row(Modifier.fillMaxWidth().padding(vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        for ((kind, icon) in listOf(Intervention.Kind.CARBOHYDRATES to Icons.Filled.Restaurant, Intervention.Kind.INSULIN to Icons.Filled.Vaccines)) {
                            Row(
                                Modifier.weight(1f).heightIn(min = 44.dp).border(1.dp, Tokens.border, RoundedCornerShape(12.dp))
                                    .clickable(role = Role.Button) { entryKind = kind },
                                horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Icon(icon, contentDescription = null, tint = Tokens.accent, modifier = Modifier.size(20.dp))
                                Text("  ${kind.shortTitle}", color = Tokens.accent, fontSize = 17.sp)
                            }
                        }
                    }
                    Divider()
                    if (interventions.isEmpty()) {
                        FootnoteRow(t("Encara no s’ha registrat cap ingesta ni administració d’insulina.", "Todavía no se ha registrado ninguna ingesta ni administración de insulina.", "No carbohydrate intake or insulin administration has been logged yet."))
                    } else {
                        interventions.forEach { intervention ->
                            Column(
                                Modifier.fillMaxWidth().combinedClickable(onClick = {}, onLongClick = { pendingDeletion = intervention }).padding(vertical = 10.dp),
                                verticalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(if (intervention.kind == Intervention.Kind.CARBOHYDRATES) Icons.Filled.Restaurant else Icons.Filled.Vaccines,
                                        contentDescription = null, tint = Tokens.secondaryText, modifier = Modifier.size(18.dp))
                                    Text("  ${intervention.kind.shortTitle}", fontSize = 17.sp, modifier = Modifier.weight(1f))
                                    Column(horizontalAlignment = Alignment.End) {
                                        Text(intervention.formattedAmount, fontSize = 17.sp)
                                        Text(time(intervention.timestamp), color = Tokens.secondaryText, fontSize = 12.sp)
                                    }
                                }
                                InterventionAnalyzer.response(intervention, glucose + after)?.let {
                                    Text(responseText(it), color = Tokens.secondaryText, fontSize = 12.sp)
                                }
                            }
                            Divider()
                        }
                    }
                    FootnoteRow(t("Registra només el que ja has ingerit o administrat. Glycosport no calcula ni recomana dosis. Mantén premut un registre per eliminar-lo.",
                        "Registra únicamente lo que ya hayas ingerido o administrado. Glycosport no calcula ni recomienda dosis. Mantén pulsado un registro para eliminarlo.",
                        "Only log what you have already consumed or administered. Glycosport does not calculate or recommend doses. Long-press an entry to delete it."))
                }
            }
            if (glucose.isEmpty()) {
                item {
                    Card {
                        Text(t("No hi ha glucosa desada per a aquesta sessió. A Android arriba de la notificació de MiniMed Mobile mentre l’activitat està en marxa.",
                            "No hay glucosa guardada para esta sesión. En Android llega de la notificación de MiniMed Mobile mientras la actividad está en marcha.",
                            "No glucose saved for this session. On Android it comes from MiniMed Mobile's notification while the activity is running."), color = Tokens.warning, fontSize = 15.sp)
                    }
                }
            }
            item {
                NormalizedActivityChart(t("Relació exercici–glucosa", "Relación ejercicio–glucosa", "Exercise–glucose relationship"), samples, glucose, interventions, low, high)
            }
            item { SessionCurves(samples, glucose, after, interventions) }
            item {
                Section(t("Resum", "Resumen", "Summary")) {
                    summary.averageGlucose?.let { LabeledRow(t("Glucosa mitjana", "Glucosa media", "Average glucose"), "$it mg/dL"); Divider() }
                    summary.glucoseChange?.let { LabeledRow(t("Variació", "Variación", "Change"), String.format(Locale.ROOT, "%+d mg/dL", it)); Divider() }
                    summary.averageHeartRate?.let { LabeledRow(t("Pols mitjà", "Pulso medio", "Average heart rate"), "$it bpm"); Divider() }
                    summary.averageTemperature?.let { LabeledRow(t("Temperatura", "Temperatura", "Temperature"), String.format(Locale.ROOT, "%.1f °C", it)); Divider() }
                    FootnoteRow(summary.classificationReason)
                }
            }
            item { Spacer(Modifier.height(24.dp)) }
        }
    }

    entryKind?.let { kind ->
        InterventionDialog(kind, summary.startedAt, maxOf(end, summary.startedAt + 60), onDismiss = { entryKind = null }) { timestamp, amount ->
            log.addIntervention(summary, timestamp, kind, amount)
            entryKind = null
        }
    }
    pendingDeletion?.let { intervention ->
        AlertDialog(
            onDismissRequest = { pendingDeletion = null },
            title = { Text(t("Eliminar aquest registre?", "¿Eliminar este registro?", "Delete this entry?")) },
            text = { Text(t("S’eliminarà definitivament aquesta anotació de Glycosport.", "Esta anotación se eliminará definitivamente de Glycosport.", "This entry will be permanently deleted from Glycosport.")) },
            confirmButton = { TextButton(onClick = { log.deleteIntervention(intervention); pendingDeletion = null }) { Text(t("Eliminar", "Eliminar", "Delete"), color = Tokens.warning) } },
            dismissButton = { TextButton(onClick = { pendingDeletion = null }) { Text(t("Cancel·lar", "Cancelar", "Cancel")) } },
            containerColor = Tokens.card,
        )
    }
}

private fun responseText(response: GlucoseResponse): String {
    val values = listOf(15, 30, 60).mapNotNull { minutes -> response.change(minutes)?.let { "$minutes′ ${if (it >= 0) "+" else ""}$it" } }
    val prefix = t("Canvi de glucosa", "Cambio de glucosa", "Glucose change")
    return if (values.isEmpty()) "$prefix: —" else "$prefix: " + values.joinToString(" · ") + " mg/dL"
}

/** Amount and time of an entry within the session (iOS InterventionEntrySheet). */
@Composable
private fun InterventionDialog(kind: Intervention.Kind, start: Long, end: Long, onDismiss: () -> Unit, onSave: (Long, Double) -> Unit) {
    val now = System.currentTimeMillis() / 1000
    var amount by remember { mutableFloatStateOf(if (kind == Intervention.Kind.CARBOHYDRATES) 10f else 1f) }
    var fraction by remember { mutableFloatStateOf(((now.coerceIn(start, end) - start).toFloat() / (end - start)).coerceIn(0f, 1f)) }
    val timestamp = start + ((end - start) * fraction).toLong()
    val step = if (kind == Intervention.Kind.CARBOHYDRATES) 1f else 0.1f
    val range = if (kind == Intervention.Kind.CARBOHYDRATES) 1f..200f else 0.1f..50f
    val label = if (kind == Intervention.Kind.CARBOHYDRATES) "${amount.roundToInt()} g" else String.format(Locale.ROOT, "%.1f U", amount)
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(kind.title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                StepperRow(t("Quantitat", "Cantidad", "Amount"), label,
                    onMinus = { amount = ((amount - step) * 10).roundToInt() / 10f; amount = amount.coerceIn(range) },
                    onPlus = { amount = ((amount + step) * 10).roundToInt() / 10f; amount = amount.coerceIn(range) })
                LabeledRow(t("Hora", "Hora", "Time"), time(timestamp))
                Slider(value = fraction, onValueChange = { fraction = it },
                    colors = SliderDefaults.colors(thumbColor = Tokens.accent, activeTrackColor = Tokens.accent))
                Text(t("Aquesta és una anotació del que ja ha succeït; no és una recomanació terapèutica.",
                    "Esta es una anotación de lo que ya ha sucedido; no es una recomendación terapéutica.",
                    "This records what has already happened; it is not therapeutic advice."), color = Tokens.secondaryText, fontSize = 13.sp)
            }
        },
        confirmButton = { TextButton(onClick = { onSave(timestamp, amount.toDouble()) }) { Text(t("Desar", "Guardar", "Save"), fontWeight = FontWeight.SemiBold) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(t("Cancel·lar", "Cancelar", "Cancel")) } },
        containerColor = Tokens.card,
    )
}

@Composable
private fun Comparisons(onBack: () -> Unit) {
    val context = LocalContext.current
    val log = ActivityLog.get(context)
    val preferences = Preferences.get(context)
    val summaries by log.summaries.collectAsStateWithLifecycle()
    val low by preferences.targetLow.collectAsStateWithLifecycle()
    val high by preferences.targetHigh.collectAsStateWithLifecycle()
    var selected by rememberSaveable { mutableStateOf(listOf<Long>()) }
    val chosen = summaries.filter { it.startedAt in selected }
    Column(Modifier.fillMaxSize()) {
        ScreenTitle(t("Comparatives", "Comparativas", "Comparisons"), onBack = onBack)
        LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            item {
                Section(t("Selecciona fins a 3 sessions", "Selecciona hasta 3 sesiones", "Select up to 3 sessions")) {
                    summaries.take(30).forEachIndexed { index, summary ->
                        if (index > 0) Divider()
                        val isSelected = summary.startedAt in selected
                        Row(
                            Modifier.fillMaxWidth().heightIn(min = 56.dp).clickable(role = Role.Checkbox) {
                                selected = when {
                                    isSelected -> selected - summary.startedAt
                                    selected.size < 3 -> selected + summary.startedAt
                                    else -> selected
                                }
                            },
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Column(Modifier.weight(1f)) {
                                Text(summary.activityName, fontSize = 17.sp)
                                Text(dateTime(summary.startedAt), color = Tokens.secondaryText, fontSize = 12.sp)
                            }
                            Icon(if (isSelected) Icons.Filled.CheckCircle else Icons.Outlined.Circle, contentDescription = null,
                                tint = if (isSelected) Tokens.accent else Tokens.tertiaryText)
                        }
                    }
                }
            }
            items(chosen) { summary ->
                NormalizedActivityChart(
                    summary.activityName + " · " + dateTime(summary.startedAt),
                    log.samplesFor(summary), log.glucoseDuring(summary), log.interventionsFor(summary), low, high,
                )
            }
            if (chosen.isNotEmpty()) {
                item {
                    Section(t("Comparació resumida", "Comparación resumida", "Summary comparison")) {
                        chosen.forEachIndexed { index, summary ->
                            if (index > 0) Divider()
                            Column(Modifier.padding(vertical = 10.dp)) {
                                Text(summary.activityName, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
                                Text(dateTime(summary.startedAt), color = Tokens.secondaryText, fontSize = 12.sp)
                                Text("${summary.durationMinutes} min · " + (summary.averageGlucose?.let { "$it mg/dL" } ?: "—"), fontSize = 15.sp)
                            }
                        }
                    }
                }
            }
            item { Spacer(Modifier.height(24.dp)) }
        }
    }
}
