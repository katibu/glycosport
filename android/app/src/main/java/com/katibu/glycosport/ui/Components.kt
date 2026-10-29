package com.katibu.glycosport.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.katibu.glycosport.core.t

private val cardShape = RoundedCornerShape(20.dp)

/** Rounded card on the paper ground (iOS: glycosportCard). */
@Composable
fun Card(modifier: Modifier = Modifier, padding: Int = 18, content: @Composable ColumnScope.() -> Unit) {
    Column(
        modifier.fillMaxWidth().background(Tokens.card, cardShape).border(1.dp, Tokens.border, cardShape).padding(padding.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        content = content,
    )
}

/** The live reading: a dark core in a white rim (iOS: glycosportInstrument). */
@Composable
fun Instrument(content: @Composable ColumnScope.() -> Unit) {
    val rim = RoundedCornerShape(30.dp)
    Column(
        Modifier.fillMaxWidth()
            .shadow(16.dp, rim, ambientColor = Color(0x331C3128), spotColor = Color(0x551C3128))
            .background(Color.White, rim).padding(6.dp)
            .background(Night.ground, RoundedCornerShape(24.dp)).padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        ProvideTextStyle(LocalTextStyle.current.copy(color = Night.text)) { content() }
    }
}

/** Centered inline title, as iOS screens show it. */
@Composable
fun ScreenTitle(title: String, onBack: (() -> Unit)? = null) {
    Box(Modifier.fillMaxWidth().heightIn(min = 52.dp), contentAlignment = Alignment.Center) {
        if (onBack != null) {
            Box(
                Modifier.align(Alignment.CenterStart).size(48.dp).clickable(role = Role.Button, onClick = onBack),
                contentAlignment = Alignment.Center,
            ) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = t("Enrere", "Atrás", "Back"), tint = Tokens.accent) }
        }
        Text(title, fontFamily = PlexSans, fontWeight = FontWeight.SemiBold, fontSize = 17.sp, modifier = Modifier.semantics { heading() })
    }
}

/** A settings section: grey header and a card of rows (iOS: Form Section). */
@Composable
fun Section(title: String, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxWidth()) {
        // A blank title is only spacing: not a heading, and silent for TalkBack.
        Text(title, color = Tokens.secondaryText, fontSize = 15.sp, modifier = Modifier.padding(start = 18.dp, bottom = 8.dp, top = 8.dp)
            .then(if (title.isBlank()) Modifier.clearAndSetSemantics {} else Modifier.semantics { heading() }))
        Column(
            Modifier.fillMaxWidth().background(Tokens.card, cardShape).padding(horizontal = 18.dp),
            content = content,
        )
    }
}

@Composable
fun Divider() {
    Box(Modifier.fillMaxWidth().height(1.dp).background(Tokens.border))
}

@Composable
fun LabeledRow(title: String, value: String, valueColor: androidx.compose.ui.graphics.Color = Tokens.secondaryText) {
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, fontSize = 17.sp, modifier = Modifier.weight(1f))
        Text(value, color = valueColor, fontSize = 17.sp, textAlign = TextAlign.End)
    }
}

@Composable
fun ActionRow(title: String, color: androidx.compose.ui.graphics.Color = Tokens.accent, enabled: Boolean = true, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 52.dp).clickable(enabled = enabled, role = Role.Button, onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
    ) { Text(title, color = if (enabled) color else Tokens.tertiaryText, fontSize = 17.sp) }
}

@Composable
fun NavigationRow(title: String, value: String, state: String? = null, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 52.dp).clickable(role = Role.Button, onClick = onClick)
            .semantics { if (state != null) stateDescription = state },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, fontSize = 17.sp, modifier = Modifier.weight(1f))
        // With a [state], the value is only a glyph (an expander's ▾); the chevron is always decorative.
        Text(value, color = Tokens.secondaryText, fontSize = 17.sp, modifier = if (state != null) Modifier.clearAndSetSemantics {} else Modifier)
        Text("  ›", color = Tokens.secondaryText, fontSize = 17.sp, modifier = Modifier.clearAndSetSemantics {})
    }
}

@Composable
fun ToggleRow(title: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 52.dp).toggleable(value = checked, role = Role.Switch, onValueChange = onChange),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, fontSize = 17.sp, modifier = Modifier.weight(1f))
        Switch(
            checked = checked, onCheckedChange = null,
            colors = SwitchDefaults.colors(checkedTrackColor = Tokens.switchOn, checkedThumbColor = Color.White),
        )
    }
}

@Composable
fun FootnoteRow(text: String, color: androidx.compose.ui.graphics.Color = Tokens.secondaryText) {
    Text(text, color = color, fontSize = 13.sp, modifier = Modifier.padding(vertical = 12.dp))
}

/** Picker with the value on the right, like iOS menu pickers. */
@Composable
fun PickerRow(title: String, options: List<Pair<String, String>>, selected: String, onSelect: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Row(
        Modifier.fillMaxWidth().heightIn(min = 52.dp).clickable(role = Role.DropdownList) { open = true },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, fontSize = 17.sp, modifier = Modifier.weight(1f))
        Box {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(options.firstOrNull { it.first == selected }?.second ?: selected, color = Tokens.accent, fontSize = 17.sp)
                Icon(Icons.Filled.UnfoldMore, contentDescription = null, tint = Tokens.accent, modifier = Modifier.size(18.dp))
            }
            DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                for ((key, label) in options) {
                    DropdownMenuItem(text = { Text(label) }, onClick = { onSelect(key); open = false })
                }
            }
        }
    }
}

@Composable
fun StepperRow(title: String, value: String, onMinus: () -> Unit, onPlus: () -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, fontSize = 17.sp, modifier = Modifier.weight(1f))
        Text(value, color = Tokens.secondaryText, fontSize = 17.sp, modifier = Modifier.padding(end = 10.dp))
        Row(Modifier.background(Tokens.border, RoundedCornerShape(50))) {
            for ((label, action, spoken) in listOf(
                Triple("−", onMinus, t("Reduir $title", "Reducir $title", "Decrease $title")),
                Triple("+", onPlus, t("Augmentar $title", "Aumentar $title", "Increase $title")),
            )) {
                Box(
                    Modifier.size(48.dp).clickable(role = Role.Button, onClick = action).semantics { contentDescription = spoken },
                    contentAlignment = Alignment.Center,
                ) { Text(label, fontSize = 20.sp, modifier = Modifier.clearAndSetSemantics {}) }
            }
        }
    }
}
