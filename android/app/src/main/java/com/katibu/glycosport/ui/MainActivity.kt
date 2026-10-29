package com.katibu.glycosport.ui

import android.content.ComponentName
import android.content.Context
import android.os.Bundle
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.SystemBarStyle
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import androidx.compose.foundation.background
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsRun
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.katibu.glycosport.BuildConfig
import com.katibu.glycosport.core.Preferences
import com.katibu.glycosport.core.t
import com.katibu.glycosport.garmin.GarminBridge
import com.katibu.glycosport.source.MiniMedNotificationListener
import kotlinx.coroutines.delay

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Paper app: dark system icons whatever the phone's dark-mode setting.
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.light(android.graphics.Color.TRANSPARENT, android.graphics.Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.light(0xFFFAFAFA.toInt(), 0xFFFAFAFA.toInt()),
        )
        Preferences.get(this)
        GarminBridge.get(this).also {
            // Emulator screenshots: adb shell am start -n com.katibu.glycosport/.ui.MainActivity --ez demoConnected true
            if (BuildConfig.DEBUG && intent.getBooleanExtra("demoConnected", false)) it.demoConnect()
        }
        setContent { GlycosportTheme { App() } }
    }
}

/** Same three tabs as the iPhone: Ara, Sessions, Ajustos. */
enum class AppTab { NOW, SESSIONS, SETTINGS }

@Composable
private fun App() {
    val context = LocalContext.current
    val language by Preferences.get(context).language.collectAsStateWithLifecycle()
    var tab by rememberSaveable { mutableStateOf(AppTab.NOW) }
    // Re-render every text when the language changes, as iOS does.
    key(language) {
        Column(Modifier.fillMaxSize().background(Tokens.background)) {
            Box(Modifier.weight(1f).statusBarsPadding()) {
                when (tab) {
                    AppTab.NOW -> NowScreen()
                    AppTab.SESSIONS -> SessionsScreen()
                    AppTab.SETTINGS -> SettingsScreen()
                }
            }
            TabBar(tab) { tab = it }
        }
    }
}

/** The selected tab, as on the iPhone (Theme.clayRed). */
private val Terracotta = Color(0xFFB5502F)

/** A floating pill with a small margin on each side, as on the iPhone. */
@Composable
private fun TabBar(selected: AppTab, onSelect: (AppTab) -> Unit) {
    val pill = RoundedCornerShape(percent = 50)
    Box(Modifier.fillMaxWidth().navigationBarsPadding().padding(start = 12.dp, end = 12.dp, top = 4.dp, bottom = 4.dp)) {
        Row(
            Modifier.fillMaxWidth()
                .shadow(6.dp, pill, ambientColor = Color.Black.copy(alpha = 0.08f), spotColor = Color.Black.copy(alpha = 0.08f))
                .background(Tokens.bar, pill)
                .border(1.dp, Tokens.border, pill)
                .padding(5.dp)
                .selectableGroup(),
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            for (tab in AppTab.entries) {
                val isSelected = tab == selected
                val (title, icon) = when (tab) {
                    AppTab.NOW -> t("Ara", "Ahora", "Now") to if (isSelected) Icons.Filled.Schedule else Icons.Outlined.Schedule
                    AppTab.SESSIONS -> t("Sessions", "Sesiones", "Sessions") to Icons.AutoMirrored.Filled.DirectionsRun
                    AppTab.SETTINGS -> t("Ajustos", "Ajustes", "Settings") to Icons.Filled.Tune
                }
                val color = if (isSelected) Terracotta else Tokens.tertiaryText
                Column(
                    Modifier.weight(1f).heightIn(min = 52.dp)
                        .clip(pill)
                        .background(if (isSelected) Terracotta.copy(alpha = 0.12f) else Color.Transparent)
                        .semantics { this.selected = isSelected }
                        .clickable(role = Role.Tab) { onSelect(tab) },
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(3.dp),
                ) {
                    Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(24.dp))
                    Text(title, color = color, fontFamily = PlexSans, fontWeight = FontWeight.Medium, fontSize = 11.sp)
                }
            }
        }
    }
}

/**
 * Current time, refreshed every 30 s so ages and freshness stay honest. It is read again each time
 * the app comes back to the screen: the 30 s timer does not run while the phone sleeps, and an old
 * reading must not look current right after unlocking.
 */
@Composable
fun rememberNow(): Long {
    var now by remember { mutableLongStateOf(System.currentTimeMillis() / 1000) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) {
                now = System.currentTimeMillis() / 1000
                delay(30_000)
            }
        }
    }
    return now
}

fun hasNotificationAccess(context: Context): Boolean {
    val enabled = Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners") ?: return false
    val component = ComponentName(context, MiniMedNotificationListener::class.java).flattenToString()
    return enabled.split(':').any { it == component }
}
