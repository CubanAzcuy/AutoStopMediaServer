package gives.robert.lgtv.ui.glass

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

/** Something to read and accept: [title], [message], then one button, [okLabel] (focused). BACK is OK too. */
@Composable
fun NoticeSheet(title: String, message: String, okLabel: String, onOk: () -> Unit) {
    GlassSheet(onDismiss = onOk) {
        val ink = LocalGlassColors.current.onGlass
        val ok = remember { FocusRequester() }
        Text(title, style = MaterialTheme.typography.headlineSmall, color = ink)
        Text(message, style = MaterialTheme.typography.bodyMedium, color = ink.copy(alpha = 0.85f))
        Spacer(Modifier.height(16.dp))
        ChoiceLine(name = null, value = okLabel, detail = null, onClick = onOk, modifier = Modifier.focusRequester(ok))
        SideEffect(Unit) { runCatching { ok.requestFocus() } }
    }
}
