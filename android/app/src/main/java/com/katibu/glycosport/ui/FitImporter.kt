package com.katibu.glycosport.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import com.katibu.glycosport.core.appLocale
import com.katibu.glycosport.core.t
import com.katibu.glycosport.sessions.ActivityLog
import com.katibu.glycosport.sessions.FitFile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.DateFormat
import java.util.Date
import java.util.Locale

/** Opens the system file picker for a Garmin .fit/.zip and shows the import outcome. */
@Composable
fun rememberFitImporter(): () -> Unit {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var message by remember { mutableStateOf<String?>(null) }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            message = withContext(Dispatchers.IO) {
                runCatching {
                    val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: error("unreadable")
                    describe(ActivityLog.get(context).importHrv(FitFile.activity(bytes)))
                }.getOrElse {
                    t("No s’ha pogut llegir el fitxer: ha de ser un FIT d’activitat de Garmin o un .zip que en contingui un.",
                        "No se ha podido leer el archivo: debe ser un FIT de actividad de Garmin o un .zip que lo contenga.",
                        "The file could not be read: it must be a Garmin activity FIT file or a .zip containing one.")
                }
            }
        }
    }
    message?.let { text ->
        AlertDialog(
            onDismissRequest = { message = null },
            title = { Text(t("Importació FIT", "Importación FIT", "FIT import")) },
            text = { Text(text) },
            confirmButton = { TextButton(onClick = { message = null }) { Text("OK") } },
        )
    }
    // Garmin files have no registered MIME type on most devices.
    return { launcher.launch(arrayOf("application/octet-stream", "application/vnd.ant.fit", "application/zip", "*/*")) }
}

private fun time(seconds: Long) = DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT, appLocale()).format(Date(seconds * 1000))

private fun describe(result: ActivityLog.HrvImportResult): String = when (result) {
    is ActivityLog.HrvImportResult.Imported -> {
        fun ms(value: Double?) = value?.let { String.format(Locale.ROOT, "%.0f ms", it) } ?: "—"
        val v = result.values
        val start = time(result.sessionStart)
        t("HRV importada a la sessió de $start: inici ${ms(v.initial)}, final ${ms(v.final)}, mitjana ${ms(v.average)} · ${v.beats} batecs.",
            "HRV importada en la sesión de $start: inicio ${ms(v.initial)}, final ${ms(v.final)}, media ${ms(v.average)} · ${v.beats} latidos.",
            "HRV imported into the $start session: start ${ms(v.initial)}, end ${ms(v.final)}, average ${ms(v.average)} · ${v.beats} beats.")
    }
    is ActivityLog.HrvImportResult.NoMatchingSession -> {
        val start = result.start?.let(::time) ?: "—"
        t("Cap sessió de Glycosport comença a $start (±3 min). El fitxer ha de ser de la mateixa activitat que va registrar el Data Field.",
            "Ninguna sesión de Glycosport empieza a las $start (±3 min). El archivo debe ser de la misma actividad que registró el Data Field.",
            "No Glycosport session starts at $start (±3 min). The file must be from the same activity the Data Field recorded.")
    }
    is ActivityLog.HrvImportResult.NoBeatToBeatData ->
        t("El fitxer no conté prou intervals entre batecs (${result.beats}). Cal activar el registre d’HRV al rellotge; sovint només funciona amb una banda de pit.",
            "El archivo no contiene suficientes intervalos entre latidos (${result.beats}). Hay que activar el registro de HRV en el reloj; a menudo solo funciona con una banda de pecho.",
            "The file does not contain enough beat-to-beat intervals (${result.beats}). Enable HRV logging on the watch; it often requires a chest strap.")
}
