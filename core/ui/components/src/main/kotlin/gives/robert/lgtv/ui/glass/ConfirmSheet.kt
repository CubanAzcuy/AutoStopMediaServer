package gives.robert.lgtv.ui.glass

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
import gives.robert.lgtv.ui.playback.ChoiceLine

/**
 * "Are you sure?": [title], [message], then [cancelLabel] (focused, the safe one) and
 * [confirmLabel]. BACK is the same as cancel.
 */
@Composable
fun ConfirmSheet(
    title: String,
    message: String,
    confirmLabel: String,
    cancelLabel: String,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
) {
    GlassSheet(onDismiss = onDismiss) {
        val ink = LocalGlassColors.current.onGlass
        val cancel = remember { FocusRequester() }
        Text(title, style = MaterialTheme.typography.headlineSmall, color = ink)
        Text(message, style = MaterialTheme.typography.bodyMedium, color = ink.copy(alpha = 0.85f))
        Spacer(Modifier.height(16.dp))
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            ChoiceLine(name = null, value = cancelLabel, detail = null, onClick = onDismiss, modifier = Modifier.focusRequester(cancel))
            ChoiceLine(name = null, value = confirmLabel, detail = null, onClick = onConfirm)
        }
        SideEffect(Unit) { runCatching { cancel.requestFocus() } }
    }
}
