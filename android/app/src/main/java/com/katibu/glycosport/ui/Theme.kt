package com.katibu.glycosport.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import com.katibu.glycosport.R

/** Same tokens as ios/App/Glycosport/DesignSystem.swift. */
object Tokens {
    val background = Color(0xFF0E1311)
    val bar = Color(0xFF111715)
    val card = Color(0xFF1C1C1E)
    val border = Color(0xFF222B27)
    val text = Color(0xFFE9ECE6)
    val secondaryText = Color(0xFFA7AFA6)
    val tertiaryText = Color(0xFF7E8780)
    val accent = Color(0xFFC27A56)           // clay, distinct from Garmin's blue
    val success = Color(0xFF62B37A)          // a data-path step that works
    val broken = Color(0xFFB5533C)           // brick: a step that is interrupted
    val unknown = Color(0xFF6E675E)          // stone: no information
    val switchOn = Color(0xFF30D158)         // every "on" switch, as on the iPhone
    val chartLine = Color(0xFF6CC9D8)        // charts keep their original colour
    val warning = Color(0xFFE8A33D)
    val warningGround = Color(0xFF2A2213)
    val glucoseHigh = Color(0xFFE06619)      // dark orange
    val glucoseCritical = Color(0xFFE30B5C)  // raspberry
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
        colorScheme = darkColorScheme(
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
