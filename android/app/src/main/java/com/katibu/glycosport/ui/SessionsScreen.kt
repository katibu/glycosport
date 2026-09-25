package com.katibu.glycosport.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsRun
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.katibu.glycosport.core.t

/**
 * Same place as on the iPhone. Receiving Garmin activity samples and the
 * session analysis are not ported to Android yet.
 */
@Composable
fun SessionsScreen() {
    Column(Modifier.fillMaxSize()) {
        ScreenTitle(t("Sessions", "Sesiones", "Sessions"))
        Column(
            Modifier.fillMaxSize().padding(32.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Icon(Icons.AutoMirrored.Filled.DirectionsRun, contentDescription = null, tint = Tokens.secondaryText, modifier = Modifier.size(56.dp))
            Text(
                t("Encara no hi ha sessions", "Todavía no hay sesiones", "No sessions yet"),
                fontSize = 22.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center,
            )
            Text(
                t("Inicia una activitat Garmin amb el Data Field Glyco. A Android, les sessions i les corbes d’activitat arribaran en una propera versió.",
                    "Inicia una actividad Garmin con el Data Field Glyco. En Android, las sesiones y las curvas de actividad llegarán en una próxima versión.",
                    "Start a Garmin activity with the Glyco Data Field. On Android, sessions and activity curves will come in a later version."),
                color = Tokens.secondaryText, fontSize = 17.sp, textAlign = TextAlign.Center,
            )
        }
    }
}
