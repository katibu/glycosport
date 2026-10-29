package com.katibu.glycosport.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import com.katibu.glycosport.R

/**
 * Same tokens as ios/App/Glycosport/DesignSystem.swift, "Mapa": a warm paper
 * ground with pine ink, like a printed excursion map. The live reading sits on
 * a dark instrument panel ([Night]), the same ground as the watch face.
 */
object Tokens {
    val background = Color(0xFFFAFAFA)   // the guide's paper
    val bar = Color(0xFFFFFFFF)
    val card = Color(0xFFFFFFFF)
    val border = Color(0xFFE4E1D8)
    val text = Color(0xFF1C3128)
    val secondaryText = Color(0xFF4A5B51)
    val tertiaryText = Color(0xFF5F6D63)    // 5.2:1 on the paper, 5.4:1 on white
    val brandInk = Color(0xFF2A2E30)          // charcoal, the logo on paper
    val accent = Color(0xFFA9603C)           // clay, darker on paper to read as text
    val success = Color(0xFF2F8F4E)          // a data-path step that works
    val broken = Color(0xFFA84A33)           // brick: a step that is interrupted
    val unknown = Color(0xFF6E675E)          // stone: no information
    val switchOn = Color(0xFF30D158)         // every "on" switch, as on the iPhone
    val chartLine = Color(0xFF2B8AC0)        // glucose blue, readable on paper
    val warning = Color(0xFF9A6412)
    val warningGround = Color(0xFFF6E7C8)
}

/** The instrument panel: the dark tokens, for the live reading only. */
object Night {
    val ground = Color(0xFF0E1311)
    val text = Color(0xFFE9ECE6)
    val secondaryText = Color(0xFFA7AFA6)
    val tertiaryText = Color(0xFF7E8780)
    val accent = Color(0xFFC27A56)
    val warning = Color(0xFFE8A33D)
    val glucoseHigh = Color(0xFFE06619)
    val glucoseCritical = Color(0xFFE30B5C)
}

/** IBM Plex, bundled under the SIL Open Font License (assets/IBM-Plex-LICENSE.txt). */
val PlexSans = FontFamily(
    Font(R.font.plex_sans_regular, FontWeight.Normal),
    Font(R.font.plex_sans_medium, FontWeight.Medium),
    Font(R.font.plex_sans_semibold, FontWeight.SemiBold),
)
val PlexCondensed = FontFamily(Font(R.font.plex_condensed_semibold, FontWeight.SemiBold))
val PlexMono = FontFamily(Font(R.font.plex_mono_regular, FontWeight.Normal))

private val base = TextStyle(fontFamily = PlexSans, color = Tokens.text)

private val typography = Typography(
    titleLarge = base.copy(fontSize = 22.sp, fontWeight = FontWeight.SemiBold),
    titleMedium = base.copy(fontSize = 17.sp, fontWeight = FontWeight.SemiBold),
    bodyLarge = base.copy(fontSize = 17.sp),
    bodyMedium = base.copy(fontSize = 15.sp),
    bodySmall = base.copy(fontSize = 13.sp),
    labelLarge = base.copy(fontSize = 15.sp, fontWeight = FontWeight.Medium),
    labelMedium = base.copy(fontSize = 12.sp, fontWeight = FontWeight.Medium),
    labelSmall = base.copy(fontSize = 11.sp, fontWeight = FontWeight.Medium),
)

@Composable
fun GlycosportTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = lightColorScheme(
            primary = Tokens.accent,
            onPrimary = Tokens.background,
            background = Tokens.background,
            onBackground = Tokens.text,
            surface = Tokens.card,
            onSurface = Tokens.text,
            error = Tokens.warning,
        ),
        typography = typography,
        content = content,
    )
}
