package gives.robert.lgtv.ui.glass

import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Button
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text

/**
 * A sheet asking for a web address: [title], what to enter ([message]), the field ([address],
 * labelled [label]), and a button ([submitLabel]) that sends it. [notice]: what happened after
 * ("Looking it up…", or why the address won't do). The field has focus when it opens.
 */
@Composable
fun AddressSheet(
    title: String,
    message: String,
    address: String,
    label: String,
    submitLabel: String,
    notice: String?,
    onAddressChange: (String) -> Unit,
    onSubmit: () -> Unit,
    onDismiss: () -> Unit,
) {
    GlassSheet(onDismiss = onDismiss) {
        val ink = LocalGlassColors.current.onGlass
        val field = remember { FocusRequester() }
        Text(title, style = MaterialTheme.typography.headlineSmall, color = ink)
        Text(message, style = MaterialTheme.typography.bodyMedium, color = ink.copy(alpha = 0.85f))
        Spacer(Modifier.height(16.dp))
        GlassTextField(
            value = address,
            onValueChange = onAddressChange,
            label = label,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Go),
            onImeAction = onSubmit,
            modifier = Modifier.fillMaxWidth().focusRequester(field),
        )
        Spacer(Modifier.height(12.dp))
        Button(onClick = onSubmit) { Text(submitLabel) }
        notice?.let { text ->
            Spacer(Modifier.height(12.dp))
            Text(text, style = MaterialTheme.typography.bodyMedium, color = ink)
        }
        SideEffect(Unit) { runCatching { field.requestFocus() } }
    }
}
