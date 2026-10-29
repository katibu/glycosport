package com.katibu.glycosport.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Restaurant
import androidx.compose.material.icons.filled.Vaccines
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.katibu.glycosport.core.appLocale
import com.katibu.glycosport.core.t
import com.katibu.glycosport.sessions.ActivitySample
import com.katibu.glycosport.sessions.Intervention
import com.katibu.glycosport.sessions.StoredGlucose
import java.text.DateFormat
import java.util.Date
import java.util.Locale

/** Same series colours as the iPhone's SessionChartPalette (light variant). */
object ChartPalette {
    // Hue and lightness both differ on paper: red, dark blue, yellow-green, light blue.
    val glucose = Color(0xFFC8102E)
    val intensity = Color(0xFF1E3A8A)
    val elevation = Color(0xFF5E8C00)
    val heartRate = Color(0xFF2A93D5)
    // Vermilion and violet: apart from every line and from each other.
    val carbohydrates = Color(0xFFC2410C)
    val insulin = Color(0xFF6D28D9)
}

data class ChartSeries(val points: List<Pair<Long, Float>>, val color: Color, val width: Dp, val dash: FloatArray? = null)

/**
 * Line chart over a session's timeline. Sessions longer than two hours scroll
 * horizontally, like the iPhone's two-hour visible window.
 */
@Composable
fun TimelineChart(
    series: List<ChartSeries>,
    start: Long,
    end: Long,
    yRange: ClosedFloatingPointRange<Float>,
    height: Dp,
    description: String,
    band: ClosedFloatingPointRange<Float>? = null,
    events: List<Intervention> = emptyList(),
) {
    // The real session length fills the width; longer than 2 h scrolls.
    val domainEnd = maxOf(end, events.maxOfOrNull { it.timestamp } ?: end, start + 300)
    val span = domainEnd - start
    val tickStep = if (span <= 1800) 300L else if (span <= 4500) 900L else 1800L
    val measurer = rememberTextMeasurer()
    val carbsIcon = rememberVectorPainter(Icons.Filled.Restaurant)
    val insulinIcon = rememberVectorPainter(Icons.Filled.Vaccines)
    // For TalkBack: span, range of the last series (real glucose on the combined chart) and entries.
    val values = series.last().points.map { it.second }
    fun number(v: Float) = if (v % 1f == 0f) v.toInt().toString() else String.format(Locale.ROOT, "%.1f", v)
    val clock = DateFormat.getTimeInstance(DateFormat.SHORT, appLocale())
    val carbs = events.count { it.kind == Intervention.Kind.CARBOHYDRATES }
    val summary = listOfNotNull(
        description,
        "${clock.format(Date(start * 1000))}–${clock.format(Date(end * 1000))}",
        values.takeIf { it.isNotEmpty() }?.let { t("Valors de ${number(it.min())} a ${number(it.max())}", "Valores de ${number(it.min())} a ${number(it.max())}", "Values from ${number(it.min())} to ${number(it.max())}") },
        events.takeIf { it.isNotEmpty() }?.let { t("CH: $carbs, insulina: ${it.size - carbs}", "CH: $carbs, insulina: ${it.size - carbs}", "Carbohydrates: $carbs, insulin: ${it.size - carbs}") },
    ).joinToString(". ")
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val visibleSeconds = minOf(domainEnd - start, 2 * 3600L).coerceAtLeast(1)
        val totalWidth = maxWidth * ((domainEnd - start).toFloat() / visibleSeconds)
        Box(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState())) {
            Canvas(Modifier.width(totalWidth).height(height).semantics { contentDescription = summary }) {
                val labelSpace = 18.dp.toPx()
                val plotHeight = size.height - labelSpace
                fun x(ts: Long) = size.width * ((ts - start).toFloat() / (domainEnd - start))
                fun y(v: Float) = plotHeight * (1 - (v - yRange.start) / (yRange.endInclusive - yRange.start))
                band?.let {
                    drawRect(Color(0x1F2ECC71), Offset(0f, y(it.endInclusive)), Size(size.width, y(it.start) - y(it.endInclusive)))
                }
                // Grid with time labels: 5, 15 or 30 minutes depending on the span.
                var tick = start - start % tickStep + tickStep
                val formatter = DateFormat.getTimeInstance(DateFormat.SHORT, appLocale())
                while (tick < domainEnd) {
                    val px = x(tick)
                    drawLine(Tokens.border, Offset(px, 0f), Offset(px, plotHeight), 1f)
                    drawText(measurer, formatter.format(Date(tick * 1000)), Offset(px + 4, plotHeight + 2),
                        style = TextStyle(fontFamily = PlexSans, fontSize = 10.sp, color = Tokens.tertiaryText))
                    tick += tickStep
                }
                for (s in series) {
                    if (s.points.size < 2) continue
                    val path = androidx.compose.ui.graphics.Path()
                    s.points.sortedBy { it.first }.forEachIndexed { index, (ts, v) ->
                        if (index == 0) path.moveTo(x(ts), y(v)) else path.lineTo(x(ts), y(v))
                    }
                    drawPath(path, s.color, style = Stroke(width = s.width.toPx(), pathEffect = s.dash?.let { PathEffect.dashPathEffect(it) }))
                }
                for (event in events) {
                    val px = x(event.timestamp)
                    val color = if (event.kind == Intervention.Kind.CARBOHYDRATES) ChartPalette.carbohydrates else ChartPalette.insulin
                    drawLine(color, Offset(px, 0f), Offset(px, plotHeight), 2.dp.toPx(),
                        pathEffect = PathEffect.dashPathEffect(if (event.kind == Intervention.Kind.CARBOHYDRATES) floatArrayOf(18f, 9f) else floatArrayOf(6f, 9f)))
                    // The moment of the entry, marked at the base with its icon and the amount below it.
                    val amount = measurer.measure(event.formattedAmount,
                        TextStyle(fontFamily = PlexSans, fontWeight = FontWeight.SemiBold, fontSize = 10.sp, color = color))
                    val radius = 11.dp.toPx()
                    val centre = Offset(px, plotHeight - amount.size.height - radius - 3.dp.toPx())
                    val amountTopLeft = Offset(px - amount.size.width / 2f, centre.y + radius + 1.dp.toPx())
                    val pad = 3.dp.toPx()
                    drawRoundRect(Tokens.card, Offset(amountTopLeft.x - pad, amountTopLeft.y),   // the dashed line runs behind it
                        Size(amount.size.width + 2 * pad, amount.size.height.toFloat()), CornerRadius(amount.size.height / 2f))
                    drawText(amount, topLeft = amountTopLeft)
                    drawCircle(Tokens.card, radius, centre)
                    drawCircle(color, radius, centre, style = Stroke(1.5.dp.toPx()))
                    val iconSize = 13.dp.toPx()
                    translate(centre.x - iconSize / 2, centre.y - iconSize / 2) {
                        with(if (event.kind == Intervention.Kind.CARBOHYDRATES) carbsIcon else insulinIcon) {
                            draw(Size(iconSize, iconSize), colorFilter = ColorFilter.tint(color))
                        }
                    }
                }
            }
        }
    }
}

/** Glucose in real mg/dL with intensity, elevation and heart rate normalised (iOS NormalizedActivityChart). */
@Composable
fun NormalizedActivityChart(
    title: String,
    samples: List<ActivitySample>,
    glucose: List<StoredGlucose>,
    interventions: List<Intervention>,
    low: Int,
    high: Int,
) {
    val start = samples.firstOrNull()?.let { it.startTimestamp ?: it.timestamp } ?: return
    val end = samples.last().timestamp
    val upper = when (glucose.maxOfOrNull { it.glucose } ?: 250) {
        in 301..Int.MAX_VALUE -> 450f
        in 251..300 -> 300f
        else -> 250f
    }
    fun normalized(values: List<Pair<Long, Double>>): List<Pair<Long, Float>> {
        if (values.size < 2) return emptyList()
        val min = values.minOf { it.second }
        val range = values.maxOf { it.second } - min
        return values.map { (ts, v) -> ts to (40 + (if (range > 0) (v - min) / range else 0.5) * (upper - 40)).toFloat() }
    }
    val series = listOf(
        ChartSeries(normalized(samples.mapNotNull { s -> (s.heartRateZone?.toDouble() ?: s.power?.toDouble())?.let { s.timestamp to it } }), ChartPalette.intensity, 2.2.dp),
        ChartSeries(normalized(samples.mapNotNull { s -> (s.totalAscent ?: s.altitude)?.let { s.timestamp to it } }), ChartPalette.elevation, 2.2.dp, floatArrayOf(24f, 12f)),
        ChartSeries(normalized(samples.mapNotNull { s -> s.heartRate?.let { s.timestamp to it.toDouble() } }), ChartPalette.heartRate, 2.2.dp, floatArrayOf(6f, 9f)),
        ChartSeries(glucose.filter { it.timestamp in start..end }.map { it.timestamp to it.glucose.toFloat() }, ChartPalette.glucose, 3.5.dp),
    )
    Card {
        Text(title, fontSize = 17.sp, fontFamily = PlexSans, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold)
        Text(
            t("L’eix vertical i l’alçada de la línia vermella representen la glucosa real en mg/dL. Intensitat, desnivell i pols estan normalitzats només per comparar quan canvien.",
                "El eje vertical y la altura de la línea roja representan la glucosa real en mg/dL. Intensidad, desnivel y pulso están normalizados solo para comparar cuándo cambian.",
                "The vertical axis and red-line height show actual glucose in mg/dL. Intensity, elevation and heart rate are normalized only to compare when they change."),
            color = Tokens.secondaryText, fontSize = 12.sp,
        )
        if (series.all { it.points.size < 2 }) {
            Text(t("No hi ha prou dades.", "No hay suficientes datos.", "Not enough data."), color = Tokens.secondaryText)
        } else {
            TimelineChart(series, start, end, 40f..upper, 230.dp, title, band = low.toFloat()..high.toFloat(), events = interventions)
            if (end - start > 2 * 3600) {
                Text(t("Llisca horitzontalment per recórrer tota l’activitat.", "Desliza horizontalmente para recorrer toda la actividad.", "Swipe horizontally to explore the full activity."), color = Tokens.secondaryText, fontSize = 12.sp)
            }
            Legend()
            TimeFooter(start, end)
            TemporaryTargetFooter(samples)
        }
    }
}

@Composable
private fun Legend() {
    Row(Modifier.fillMaxWidth()) {
        for ((label, color) in listOf(
            t("Glucosa", "Glucosa", "Glucose") to ChartPalette.glucose,
            t("Intensitat", "Intensidad", "Intensity") to ChartPalette.intensity,
            t("Desnivell", "Desnivel", "Elevation") to ChartPalette.elevation,
            t("Pols", "Pulso", "Heart rate") to ChartPalette.heartRate,
        )) {
            Row(Modifier.weight(1f)) {
                Canvas(Modifier.width(14.dp).height(10.dp).padding(top = 5.dp)) { drawLine(color, Offset(0f, 0f), Offset(size.width, 0f), 3.dp.toPx()) }
                Text(" $label", fontSize = 11.sp, color = Tokens.secondaryText)
            }
        }
    }
}

@Composable
fun TimeFooter(start: Long, end: Long) {
    val formatter = DateFormat.getTimeInstance(DateFormat.SHORT, appLocale())
    Row(Modifier.fillMaxWidth()) {
        Text("▶ " + formatter.format(Date(start * 1000)), fontSize = 11.sp, color = Tokens.secondaryText, modifier = Modifier.weight(1f))
        Text("■ " + formatter.format(Date(end * 1000)), fontSize = 11.sp, color = Tokens.secondaryText)
    }
}

@Composable
private fun TemporaryTargetFooter(samples: List<ActivitySample>) {
    val active = samples.mapNotNull { s -> s.temporaryTargetMinutes?.takeIf { it > 0 }?.let { s.timestamp to s.timestamp + it * 60L } }
    if (active.isEmpty()) return
    val formatter = DateFormat.getTimeInstance(DateFormat.SHORT, appLocale())
    Text(
        t("Objectiu temporal detectat", "Objetivo temporal detectado", "Temporary target detected") +
            ": ${formatter.format(Date(active.minOf { it.first } * 1000))}–${formatter.format(Date(active.maxOf { it.second } * 1000))}",
        fontSize = 12.sp, color = Tokens.secondaryText,
    )
}

/** Per-metric curves of a session (iOS SessionCurvesSection). */
@Composable
fun SessionCurves(
    samples: List<ActivitySample>,
    glucose: List<StoredGlucose>,
    postExercise: List<StoredGlucose>,
    interventions: List<Intervention>,
) {
    val start = samples.firstOrNull()?.let { it.startTimestamp ?: it.timestamp } ?: return
    val end = samples.last().timestamp
    val heartRate = samples.mapNotNull { s -> s.heartRate?.let { s.timestamp to it.toFloat() } }
    val intensity = samples.mapNotNull { s -> (s.heartRateZone?.toFloat() ?: s.power?.let { it / 100f })?.let { s.timestamp to it } }
    val elevation = samples.mapNotNull { s -> (s.totalAscent ?: s.altitude)?.let { s.timestamp to it.toFloat() } }
    val glucosePoints = glucose.map { it.timestamp to it.glucose.toFloat() }
    Card {
        Text(t("Corbes de la sessió", "Curvas de la sesión", "Session curves"), fontSize = 17.sp, fontFamily = PlexSans, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold)
        if (listOf(glucosePoints, heartRate, intensity, elevation).all { it.size < 2 }) {
            Text(t("Encara no hi ha prou mostres per dibuixar les corbes.", "Todavía no hay suficientes muestras para dibujar las curvas.", "There are not enough samples to draw the curves yet."), color = Tokens.secondaryText)
            return@Card
        }
        if (glucosePoints.size >= 2) {
            Curve(t("Glucosa", "Glucosa", "Glucose"), ChartSeries(glucosePoints, ChartPalette.glucose, 3.dp), start, end, 150.dp, interventions)
            Column {
                Text(t("Glucosa: hora posterior", "Glucosa: hora posterior", "Glucose: following hour"), fontSize = 15.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold)
                if (postExercise.size >= 2) {
                    TimelineChart(listOf(ChartSeries(postExercise.map { it.timestamp to it.glucose.toFloat() }, ChartPalette.glucose, 3.dp)),
                        end, end + 3600, rangeOf(postExercise.map { it.glucose.toFloat() }), 130.dp, t("Glucosa: hora posterior", "Glucosa: hora posterior", "Glucose: following hour"))
                    TimeFooter(end, end + 3600)
                } else {
                    Text(t("Encara no hi ha lectures guardades durant l’hora posterior.", "Todavía no hay lecturas guardadas durante la hora posterior.", "No readings have been saved during the following hour yet."), color = Tokens.secondaryText, fontSize = 12.sp)
                }
            }
        }
        if (intensity.size >= 2) Curve(t("Intensitat de l’exercici", "Intensidad del ejercicio", "Exercise intensity"), ChartSeries(intensity, ChartPalette.intensity, 2.4.dp), start, end, 130.dp)
        if (elevation.size >= 2) Curve(t("Desnivell", "Desnivel", "Elevation"), ChartSeries(elevation, ChartPalette.elevation, 2.4.dp, floatArrayOf(24f, 12f)), start, end, 130.dp)
        if (heartRate.size >= 2) Curve(t("Pols", "Pulso", "Heart rate"), ChartSeries(heartRate, ChartPalette.heartRate, 2.4.dp, floatArrayOf(6f, 9f)), start, end, 130.dp)
    }
}

@Composable
private fun Curve(title: String, series: ChartSeries, start: Long, end: Long, height: Dp, events: List<Intervention> = emptyList()) {
    Column {
        Text(title, fontSize = 15.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold)
        TimelineChart(listOf(series), start, end, rangeOf(series.points.map { it.second }), height, title, events = events)
        TimeFooter(start, end)
    }
}

private fun rangeOf(values: List<Float>): ClosedFloatingPointRange<Float> {
    val min = values.minOrNull() ?: 0f
    val max = values.maxOrNull() ?: 1f
    val pad = maxOf((max - min) * 0.1f, 1f)
    return (min - pad)..(max + pad)
}
