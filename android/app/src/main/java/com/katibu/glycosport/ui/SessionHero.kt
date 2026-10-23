package com.katibu.glycosport.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.katibu.glycosport.R
import com.katibu.glycosport.sessions.ActivitySample
import com.katibu.glycosport.sessions.ActivitySummary
import kotlin.math.sin

/**
 * Top of a session, chosen by the Garmin sport as on the iPhone: a photo for
 * cycling, swimming, walking or hiking, yoga and strength or training; otherwise
 * drawn from the session itself: relief for mountain runs, the elevation
 * profile as stacked ridges when there is altitude, heart-rate bars without it.
 */
enum class HeroKind { RELIEF, RIDGES, PULSE }

fun heroPhoto(sport: Int?, subSport: Int?): Int? = when {
    subSport == 19 -> R.drawable.session_yoga
    subSport == 20 || sport == 10 -> R.drawable.session_strength
    sport == 2 -> R.drawable.session_cycling
    sport == 5 -> R.drawable.session_swimming
    sport == 11 || sport == 17 -> R.drawable.session_walking
    else -> null
}

fun heroKind(sport: Int?, subSport: Int?, altitudes: List<Double>): HeroKind {
    if (subSport == 19 || subSport == 20 || sport == 10) return HeroKind.PULSE
    val climb = (altitudes.maxOrNull() ?: 0.0) - (altitudes.minOrNull() ?: 0.0)
    if (sport == 17 || (sport in listOf(1, 11) && climb >= 150)) return HeroKind.RELIEF
    return if (altitudes.size >= 2) HeroKind.RIDGES else HeroKind.PULSE
}

/** Evenly spaced values, so long sessions draw as fast as short ones. */
private fun resample(values: List<Double>, count: Int): List<Double> =
    if (values.size <= count) values else List(count) { values[it * (values.size - 1) / (count - 1)] }

private val ridgeInk = Color(0xFF9A7C58)

@Composable
fun SessionHero(summary: ActivitySummary, samples: List<ActivitySample>, title: String, subtitle: String) {
    val altitudes = samples.mapNotNull { it.altitude }
    val kind = heroKind(summary.sport, summary.subSport, altitudes)
    val shape = RoundedCornerShape(20.dp)
    val photo = heroPhoto(summary.sport, summary.subSport)
    Box(Modifier.fillMaxWidth().height(190.dp).clip(shape).background(Tokens.card)) {
        if (photo != null) Image(painterResource(photo), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        else when (kind) {
            HeroKind.RELIEF -> Image(
                painterResource(R.drawable.session_relief), contentDescription = null,
                contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize(),
                colorFilter = ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0.85f) }),
            )
            HeroKind.RIDGES -> Canvas(Modifier.fillMaxSize().background(Color(0xFFF0EBE3))) {
                val points = resample(altitudes, 60)
                val low = points.min(); val span = maxOf(points.max() - low, 1.0)
                // The real profile in clay on top, softer echoes of it below.
                for (layer in 9 downTo 0) {
                    val path = Path()
                    points.forEachIndexed { index, value ->
                        val x = size.width * index / (points.size - 1)
                        val wobble = if (layer == 0) 0.0 else sin(index * 0.22 + layer * 0.9) * 0.05
                        val y = (24 + layer * 11).dp.toPx() + size.height * 0.4f * (1 - (value - low) / span + wobble).toFloat()
                        if (index == 0) path.moveTo(x, y) else path.lineTo(x, y)
                    }
                    drawPath(
                        path,
                        if (layer == 0) Tokens.accent else ridgeInk.copy(alpha = 0.5f - layer * 0.04f),
                        style = Stroke(width = if (layer == 0) 2.4.dp.toPx() else 1.dp.toPx(), join = StrokeJoin.Round),
                    )
                }
            }
            HeroKind.PULSE -> Canvas(Modifier.fillMaxSize().background(Color(0xFFF3E6DC))) {
                val values = resample(samples.mapNotNull { it.heartRate?.toDouble() }, 64)
                if (values.isEmpty()) return@Canvas
                val low = values.min(); val span = maxOf(values.max() - low, 1.0)
                val step = size.width / values.size
                values.forEachIndexed { index, value ->
                    val intensity = ((value - low) / span).toFloat()
                    val height = (0.15f + 0.85f * intensity) * (size.height - 30.dp.toPx())
                    drawRoundRect(
                        Tokens.accent.copy(alpha = 0.25f + 0.55f * intensity),
                        Offset(index * step + 1, size.height - height), Size(maxOf(step - 2.5f, 1.5f), height),
                        CornerRadius(1.7.dp.toPx()),
                    )
                }
            }
        }
        // Strong enough for the date and title to read over any photo.
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.55f to Tokens.card.copy(alpha = 0f), 0.85f to Tokens.card.copy(alpha = 0.9f), 1f to Tokens.card)))
        // Sport on the left, date on the right, on one line.
        Row(Modifier.align(Alignment.BottomStart).fillMaxWidth().padding(start = 18.dp, end = 18.dp, bottom = 10.dp)) {
            Text(title, fontFamily = PlexSans, fontWeight = FontWeight.SemiBold, fontSize = 22.sp, color = Tokens.text, maxLines = 1,
                overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f).alignByBaseline())
            Text(subtitle.uppercase(), fontFamily = PlexCondensed, fontWeight = FontWeight.SemiBold, fontSize = 13.sp, letterSpacing = 1.2.sp,
                color = Tokens.secondaryText, maxLines = 1, modifier = Modifier.padding(start = 12.dp).alignByBaseline())
        }
    }
}
