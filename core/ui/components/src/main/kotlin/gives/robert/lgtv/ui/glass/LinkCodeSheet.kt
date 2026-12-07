package gives.robert.lgtv.ui.glass

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import gives.robert.lgtv.ui.QrCode
import gives.robert.lgtv.ui.playback.ChoiceLine

/**
 * Linking another service by a code entered on a phone: [title], [message], then (while there's
 * one) the [code] large with a QR code of [url] beside it, and one button, [actionLabel] (Cancel,
 * Try again; focused). BACK is [onClose].
 */
@Composable
fun LinkCodeSheet(
    title: String,
    message: String,
    code: String?,
    url: String?,
    actionLabel: String,
    onAction: () -> Unit,
    onClose: () -> Unit,
) {
    GlassSheet(onDismiss = onClose) {
        val ink = LocalGlassColors.current.onGlass
        val action = remember { FocusRequester() }
        Text(title, style = MaterialTheme.typography.headlineSmall, color = ink)
        Text(message, style = MaterialTheme.typography.bodyMedium, color = ink.copy(alpha = 0.85f))
        if (code != null) {
            Spacer(Modifier.height(16.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(24.dp), verticalAlignment = Alignment.CenterVertically) {
                url?.let { address -> QrCode(data = address, modifier = Modifier.size(160.dp)) }
                Text(code, style = MaterialTheme.typography.displaySmall.copy(fontFamily = FontFamily.Monospace), color = ink)
            }
        }
        Spacer(Modifier.height(16.dp))
        ChoiceLine(name = null, value = actionLabel, detail = null, onClick = onAction, modifier = Modifier.focusRequester(action))
        SideEffect(Unit) { runCatching { action.requestFocus() } }
    }
}
