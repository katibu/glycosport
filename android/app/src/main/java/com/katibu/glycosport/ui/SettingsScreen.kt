package com.katibu.glycosport.ui

import android.content.Context
import android.content.Intent
import android.provider.Settings
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.katibu.glycosport.BuildConfig
import com.katibu.glycosport.core.Preferences
import com.katibu.glycosport.core.appLocale
import com.katibu.glycosport.core.t
import com.katibu.glycosport.garmin.GarminBridge
import com.katibu.glycosport.source.CapturedNotification
import com.katibu.glycosport.source.ReadingRepository
import java.text.DateFormat
import java.util.Date

/** "Ajustos", in the same order as the iPhone. */
@Composable
fun SettingsScreen() {
    var showsLog by rememberSaveable { mutableStateOf(false) }
    if (showsLog) NotificationLogScreen(onBack = { showsLog = false }) else SettingsList(onOpenLog = { showsLog = true })
}

@Composable
private fun SettingsList(onOpenLog: () -> Unit) {
    val context = LocalContext.current
    val importSessions = rememberSessionImporter()
    val preferences = Preferences.get(context)
    val repository = ReadingRepository.get(context)
    val bridge = GarminBridge.get(context)
    val captures by repository.captures.collectAsStateWithLifecycle()
    val garminState by bridge.state.collectAsStateWithLifecycle()
    val garminDetail by bridge.detail.collectAsStateWithLifecycle()
    val autoSend by preferences.garminAutoSend.collectAsStateWithLifecycle()
    val unit by preferences.unit.collectAsStateWithLifecycle()
    val low by preferences.targetLow.collectAsStateWithLifecycle()
    val high by preferences.targetHigh.collectAsStateWithLifecycle()
    val language by preferences.language.collectAsStateWithLifecycle()
    val alias by preferences.alias.collectAsStateWithLifecycle()
    val access = hasNotificationAccess(context)

    Column(Modifier.fillMaxSize()) {
        ScreenTitle(t("Ajustos", "Ajustes", "Settings"))
        LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            item {
                Section(t("Font de dades", "Fuente de datos", "Data source")) {
                    LabeledRow("MiniMed Mobile", if (access) t("Notificació", "Notificación", "Notification") else t("Sense permís", "Sin permiso", "No permission"),
                        valueColor = if (access) Tokens.secondaryText else Tokens.warning)
                    Divider()
                    ActionRow(t("Accés a les notificacions", "Acceso a las notificaciones", "Notification access")) {
                        context.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    }
                    Divider()
                    NavigationRow(t("Registre de notificacions", "Registro de notificaciones", "Notification log"), "${captures.size}", onOpenLog)
                    if (BuildConfig.DEBUG) {
                        Divider()
                        ActionRow(t("Notificació de prova (depuració)", "Notificación de prueba (depuración)", "Test notification (debug)")) {
                            DebugNotification.post(context)
                        }
                        Divider()
                        ActionRow(t("Sessió de prova (depuració)", "Sesión de prueba (depuración)", "Test session (debug)")) {
                            DebugSession.create(context)
                        }
                    }
                    Divider()
                    FootnoteRow(t(
                        "Sense Internet: Glycosport llegeix només la notificació de MiniMed Mobile en aquest telèfon i no la modifica mai. CareLink arribarà en una propera versió.",
                        "Sin Internet: Glycosport solo lee la notificación de MiniMed Mobile en este teléfono y nunca la modifica. CareLink llegará en una próxima versión.",
                        "No Internet: Glycosport only reads MiniMed Mobile's notification on this phone and never changes it. CareLink will come in a later version.",
                    ))
                }
            }
            item {
                Section("Garmin") {
                    LabeledRow(t("Estat", "Estado", "Status"), when (garminState) {
                        GarminBridge.State.STARTING -> t("Iniciant", "Iniciando", "Starting")
                        GarminBridge.State.READY -> t("Preparat", "Preparado", "Ready")
                        GarminBridge.State.NO_WATCH -> t("Sense rellotge", "Sin reloj", "No watch")
                        GarminBridge.State.SENT -> t("Enviat", "Enviado", "Sent")
                        GarminBridge.State.ERROR -> t("Garmin Connect no disponible", "Garmin Connect no disponible", "Garmin Connect unavailable")
                    })
                    Divider()
                    ToggleRow(t("Enviar cada lectura nova", "Enviar cada lectura nueva", "Send every new reading"), autoSend, preferences::setGarminAutoSend)
                    Divider()
                    ActionRow(t("Enviar la lectura ara", "Enviar la lectura ahora", "Send the reading now"), enabled = repository.latest.value != null) {
                        repository.latest.value?.let(bridge::send)
                    }
                    garminDetail?.let { Divider(); FootnoteRow(it, Tokens.tertiaryText) }
                }
            }
            item {
                Section(t("Glucosa", "Glucosa", "Glucose")) {
                    PickerRow(
                        t("Unitats", "Unidades", "Units"),
                        listOf("auto" to t("Com a MiniMed Mobile", "Como en MiniMed Mobile", "As in MiniMed Mobile"), "mgdl" to "mg/dL", "mmol" to "mmol/L"),
                        unit, preferences::setUnit,
                    )
                    Divider()
                    StepperRow(t("Franja: mínim", "Franja: mínimo", "Range: low"), "$low mg/dL",
                        onMinus = { preferences.setTargetLow((low - 1).coerceIn(54, 100)) },
                        onPlus = { preferences.setTargetLow((low + 1).coerceIn(54, 100)) })
                    Divider()
                    StepperRow(t("Franja: màxim", "Franja: máximo", "Range: high"), "$high mg/dL",
                        onMinus = { preferences.setTargetHigh((high - 5).coerceIn(120, 250)) },
                        onPlus = { preferences.setTargetHigh((high + 5).coerceIn(120, 250)) })
                    Divider()
                    LabeledRow(t("Frescor", "Frescura", "Freshness"), t("recent ≤ 10 min · obsoleta > 15 min", "reciente ≤ 10 min · antigua > 15 min", "recent ≤ 10 min · stale > 15 min"))
                    Divider()
                    FootnoteRow(t(
                        "La franja es dibuixa a les gràfiques i dona color a la lectura, al telèfon i al Garmin: blanc dins la franja, taronja per sobre fins a 250 mg/dL, vermell per sota o per sobre de 250. No és una recomanació. La frescor és fixa per seguretat i és la mateixa a l’iPhone, a Android i al Garmin.",
                        "La franja se dibuja en las gráficas y da color a la lectura, en el teléfono y en el Garmin: blanco dentro de la franja, naranja por encima hasta 250 mg/dL, rojo por debajo o por encima de 250. No es una recomendación. La frescura es fija por seguridad y es la misma en el iPhone, en Android y en el Garmin.",
                        "The range is drawn on the charts and colours the reading on the phone and the Garmin: white in range, orange above it up to 250 mg/dL, red below it or above 250. It is not a recommendation. Freshness is fixed for safety and is the same on iPhone, Android and the Garmin.",
                    ))
                }
            }
            item {
                Section(t("Perfil", "Perfil", "Profile")) {
                    BasicTextField(
                        value = alias, onValueChange = preferences::setAlias, singleLine = true,
                        textStyle = TextStyle(fontFamily = PlexSans, fontSize = 17.sp, color = Tokens.text),
                        cursorBrush = SolidColor(Tokens.accent),
                        modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(vertical = 14.dp),
                        decorationBox = { field ->
                            if (alias.isEmpty()) Text(t("Nom o àlies", "Nombre o alias", "Name or alias"), color = Tokens.tertiaryText, fontSize = 17.sp)
                            field()
                        },
                    )
                    Divider()
                    FootnoteRow(t("L’àlies només es desa en aquest telèfon.", "El alias solo se guarda en este teléfono.", "The alias is stored only on this phone."))
                }
            }
            item {
                Section(t("Idioma", "Idioma", "Language")) {
                    PickerRow(
                        t("Idioma de l’aplicació", "Idioma de la aplicación", "App language"),
                        listOf("system" to "Sistema", "ca" to "Català", "es" to "Español", "en" to "English"),
                        language, preferences::setLanguage,
                    )
                }
            }
            item {
                val sessions by com.katibu.glycosport.sessions.ActivityLog.get(context).summaries.collectAsStateWithLifecycle()
                Section(t("Dades i exportació", "Datos y exportación", "Data and export")) {
                    LabeledRow(t("Sessions guardades", "Sesiones guardadas", "Saved sessions"), "${sessions.size}")
                    Divider()
                    ActionRow(t("Exportar CSV", "Exportar CSV", "Export CSV")) {
                        shareExport(context, "glycosport-sessions.csv", "text/csv", com.katibu.glycosport.sessions.ActivityLog.get(context).csv())
                    }
                    Divider()
                    ActionRow(t("Exportar JSON complet", "Exportar JSON completo", "Export full JSON")) {
                        shareExport(context, "glycosport-sessions.json", "application/json", com.katibu.glycosport.sessions.ActivityLog.get(context).json())
                    }
                    Divider()
                    ActionRow(t("Importar sessions (JSON)", "Importar sesiones (JSON)", "Import sessions (JSON)"), onClick = importSessions)
                    Divider()
                    FootnoteRow(t("Els fitxers poden contenir glucosa i localització. Comparteix-los només amb persones de confiança.",
                        "Los archivos pueden contener glucosa y ubicación. Compártelos solo con personas de confianza.",
                        "Files may contain glucose and location. Share them only with trusted people."))
                }
            }
            item {
                Section(t("Sobre Glycosport", "Acerca de Glycosport", "About Glycosport")) {
                    LabeledRow(t("Versió", "Versión", "Version"), "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})")
                    Divider()
                    LabeledRow(t("Tipografia", "Tipografía", "Typeface"), "IBM Plex · SIL OFL 1.1")
                    Divider()
                    FootnoteRow(t(
                        "Glycosport és informatiu i només de lectura: no controla la bomba, no calcula dosis i no substitueix les alarmes oficials.",
                        "Glycosport es informativo y solo de lectura: no controla la bomba, no calcula dosis y no sustituye las alarmas oficiales.",
                        "Glycosport is informational and read only: it does not control the pump, calculate doses or replace official alarms.",
                    ))
                }
            }
            item { Spacer(Modifier.height(24.dp)) }
        }
    }
}

/** Proof of concept (ADR-008): every MiniMed Mobile notification and its outcome. */
@Composable
private fun NotificationLogScreen(onBack: () -> Unit) {
    val context = LocalContext.current
    val repository = ReadingRepository.get(context)
    val captures by repository.captures.collectAsStateWithLifecycle()
    var showsFullText by rememberSaveable { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        ScreenTitle(t("Registre de notificacions", "Registro de notificaciones", "Notification log"), onBack = onBack)
        LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            item {
                Section(t("Prova de concepte (ADR-008)", "Prueba de concepto (ADR-008)", "Proof of concept (ADR-008)")) {
                    FootnoteRow(t(
                        "Cada notificació de MiniMed Mobile queda aquí amb el motiu pel qual s’ha acceptat o rebutjat. «Compartir forma» envia el text amb les xifres substituïdes per #.",
                        "Cada notificación de MiniMed Mobile queda aquí con el motivo por el que se ha aceptado o rechazado. «Compartir forma» envía el texto con las cifras sustituidas por #.",
                        "Each MiniMed Mobile notification is listed with why it was accepted or rejected. “Share shape” sends the text with digits replaced by #.",
                    ))
                    Divider()
                    ActionRow(if (showsFullText) t("Amagar text", "Ocultar texto", "Hide text") else t("Mostrar text", "Mostrar texto", "Show text")) { showsFullText = !showsFullText }
                    Divider()
                    ActionRow(t("Compartir forma", "Compartir forma", "Share shape"), enabled = captures.isNotEmpty()) { shareShapes(context, captures) }
                    Divider()
                    ActionRow(t("Esborrar registre", "Borrar registro", "Clear log"), color = Tokens.warning, enabled = captures.isNotEmpty()) { repository.clearCaptures() }
                }
            }
            if (captures.isEmpty()) {
                item {
                    Text(t("Encara no s’ha rebut cap notificació de MiniMed Mobile.", "Todavía no se ha recibido ninguna notificación de MiniMed Mobile.", "No MiniMed Mobile notification received yet."), color = Tokens.secondaryText)
                }
            }
            items(captures) { capture -> CaptureCard(capture, showsFullText) }
            item { Spacer(Modifier.height(24.dp)) }
        }
    }
}

@Composable
private fun CaptureCard(capture: CapturedNotification, showsFullText: Boolean) {
    Card {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(DateFormat.getDateTimeInstance(DateFormat.SHORT, DateFormat.MEDIUM, appLocale()).format(Date(capture.at)), fontSize = 13.sp, modifier = Modifier.weight(1f))
            Text(capture.outcome, color = if (capture.accepted) Tokens.accent else Tokens.warning, fontSize = 13.sp)
        }
        Text(if (showsFullText) capture.text else capture.maskedShape, fontFamily = PlexMono, fontSize = 12.sp, color = Tokens.secondaryText)
    }
}

private fun shareShapes(context: Context, captures: List<CapturedNotification>) {
    val body = captures.joinToString("\n") { "${it.outcome}: ${it.maskedShape}" }
    val intent = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, body)
    context.startActivity(Intent.createChooser(intent, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}
