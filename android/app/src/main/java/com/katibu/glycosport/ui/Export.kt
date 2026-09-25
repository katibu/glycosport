package com.katibu.glycosport.ui

import android.content.Context
import android.content.Intent
import androidx.core.content.FileProvider
import java.io.File

/** Writes an export to the private cache and opens the share sheet. */
fun shareExport(context: Context, filename: String, mimeType: String, content: String) {
    val directory = File(context.cacheDir, "exports").apply { mkdirs() }
    val file = File(directory, filename).apply { writeText(content) }
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.exports", file)
    val intent = Intent(Intent.ACTION_SEND).setType(mimeType).putExtra(Intent.EXTRA_STREAM, uri)
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    context.startActivity(Intent.createChooser(intent, filename).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}
