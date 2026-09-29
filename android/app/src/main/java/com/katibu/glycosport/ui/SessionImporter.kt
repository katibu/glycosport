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
import com.katibu.glycosport.core.t
import com.katibu.glycosport.sessions.ActivityLog
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Picks a full JSON export (Android or iPhone) and merges its sessions. */
@Composable
fun rememberSessionImporter(): () -> Unit {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var message by remember { mutableStateOf<String?>(null) }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            message = withContext(Dispatchers.IO) {
                runCatching {
                    val text = context.contentResolver.openInputStream(uri)?.use { it.readBytes().decodeToString() } ?: error("unreadable")
                    val r = ActivityLog.get(context).importJson(text)
                    t("Fitxer amb ${r.sessionsInFile} sessions: ${r.newSessions} de noves i ${r.newInterventions} anotacions de CH o insulina. Les que ja hi eren no s’han tocat.",
                        "Archivo con ${r.sessionsInFile} sesiones: ${r.newSessions} nuevas y ${r.newInterventions} anotaciones de CH o insulina. Las que ya estaban no se han tocado.",
                        "File with ${r.sessionsInFile} sessions: ${r.newSessions} new and ${r.newInterventions} CH or insulin entries. Existing ones were left untouched.")
                }.getOrElse {
                    t("No s’ha pogut llegir el fitxer: ha de ser l’exportació «JSON complet» de Glycosport.",
                        "No se ha podido leer el archivo: debe ser la exportación «JSON completo» de Glycosport.",
                        "The file could not be read: it must be a Glycosport “full JSON” export.")
                }
            }
        }
    }
    message?.let { text ->
        AlertDialog(
            onDismissRequest = { message = null },
            title = { Text(t("Importació de sessions", "Importación de sesiones", "Sessions import")) },
            text = { Text(text) },
            confirmButton = { TextButton(onClick = { message = null }) { Text("OK") } },
        )
    }
    // Files shared from an iPhone often arrive without a JSON MIME type.
    return { launcher.launch(arrayOf("application/json", "text/plain", "application/octet-stream", "*/*")) }
}
