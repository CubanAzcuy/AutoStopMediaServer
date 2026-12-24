package gives.robert.lgtv.feature.main.impl.main

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import gives.robert.lgtv.ui.glass.GlassSheet
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.playback.ChoiceLine

/** The signed-in settings panel (the gear in the bar): one line per row, the first focused. BACK closes. */
@Composable
fun AccountSettingsSheet(rows: List<SettingsRow>, onPick: (SettingsAction) -> Unit, onClose: () -> Unit) {
    GlassSheet(onDismiss = onClose) {
        val firstRow = remember { FocusRequester() }
        Text("Settings", style = MaterialTheme.typography.headlineSmall, color = LocalGlassColors.current.onGlass)
        Spacer(Modifier.height(16.dp))
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            rows.forEachIndexed { index, row ->
                ChoiceLine(
                    name = null,
                    value = row.label,
                    detail = row.detail,
                    onClick = { onPick(row.action) },
                    modifier = if (index == 0) Modifier.focusRequester(firstRow) else Modifier,
                )
            }
        }
        SideEffect(Unit) { runCatching { firstRow.requestFocus() } }
    }
}
