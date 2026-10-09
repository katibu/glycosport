package com.katibu.glycosport.ui

import android.widget.Toast
import android.content.Context
import android.content.Intent
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Share
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.TextButton
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import com.katibu.glycosport.core.t
import com.katibu.glycosport.sessions.ActivityLog
import java.io.File

/** "Export sessions": asks for the format, builds the file off the main thread with a spinner, then opens the share sheet. */
@Composable
fun ExportRow() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var preparing by remember { mutableStateOf(false) }
    var choosing by remember { mutableStateOf(false) }
    fun export(filename: String, mimeType: String, content: () -> String) {
        choosing = false
        preparing = true
        scope.launch {
            runCatching { withContext(Dispatchers.IO) { write(context, filename, content()) } }
                .onSuccess { share(context, it, filename, mimeType) }
                .onFailure {
                    Toast.makeText(context, t("No s’ha pogut preparar l’exportació.", "No se ha podido preparar la exportación.", "The export could not be prepared."), Toast.LENGTH_LONG).show()
                }
            preparing = false
        }
    }
    Row(
        Modifier.fillMaxWidth().heightIn(min = 52.dp).clickable(enabled = !preparing, role = Role.Button) { choosing = true },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(t("Exportar sessions", "Exportar sesiones", "Export sessions"), color = Tokens.accent, fontSize = 17.sp, modifier = Modifier.weight(1f))
        if (preparing) CircularProgressIndicator(Modifier.size(20.dp), color = Tokens.secondaryText, strokeWidth = 2.dp)
        else Icon(Icons.Filled.Share, contentDescription = null, tint = Tokens.secondaryText, modifier = Modifier.size(20.dp))
    }
    if (choosing) {
        val log = ActivityLog.get(context)
        AlertDialog(
            onDismissRequest = { choosing = false },
            title = { Text(t("Format", "Formato", "Format")) },
            text = {
                Column {
                    TextButton(onClick = { export("glycosport-sessions.json", "application/json") { log.json() } }) {
                        Text(t("JSON complet (es pot tornar a importar)", "JSON completo (se puede volver a importar)", "Full JSON (can be imported again)"))
                    }
                    TextButton(onClick = { export("glycosport-sessions.csv", "text/csv") { log.csv() } }) { Text("CSV") }
                }
            },
            confirmButton = {},
            dismissButton = { TextButton(onClick = { choosing = false }) { Text(t("Cancel·lar", "Cancelar", "Cancel")) } },
        )
    }
}

private fun write(context: Context, filename: String, content: String): File {
    val directory = File(context.cacheDir, "exports").apply { mkdirs() }
    return File(directory, filename).apply { writeText(content) }
}

private fun share(context: Context, file: File, filename: String, mimeType: String) {
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.exports", file)
    val intent = Intent(Intent.ACTION_SEND).setType(mimeType).putExtra(Intent.EXTRA_STREAM, uri)
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    context.startActivity(Intent.createChooser(intent, filename).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}
