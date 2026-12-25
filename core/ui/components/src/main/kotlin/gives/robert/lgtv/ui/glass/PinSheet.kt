package gives.robert.lgtv.ui.glass

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.unit.dp
import androidx.tv.material3.ClickableSurfaceDefaults
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Surface
import androidx.tv.material3.Text

/** A PIN is this many digits. */
const val PIN_LENGTH = 4

/** The pad's keys, row by row: digits, then delete, 0, and nothing. */
private val PadRows = listOf(listOf("1", "2", "3"), listOf("4", "5", "6"), listOf("7", "8", "9"), listOf(DELETE, "0", ""))
private const val DELETE = "⌫"
private val DigitKeys = mapOf(
    Key.Zero to '0', Key.One to '1', Key.Two to '2', Key.Three to '3', Key.Four to '4',
    Key.Five to '5', Key.Six to '6', Key.Seven to '7', Key.Eight to '8', Key.Nine to '9',
)

/**
 * Asks for a 4-digit PIN in a [GlassSheet]: [title] ("Enter Rob's PIN"), [message] under it (help,
 * or why the last try was wrong), four dots, and a number pad (D-pad and OK; a remote's number
 * keys and delete work too). Once 4 digits are in it calls [onEntered] and clears, ready for
 * another try. BACK calls [onDismiss].
 * ```
 * pinPrompt?.let { prompt -> PinSheet(prompt.title, prompt.error, onEntered = prompt.onEntered, onDismiss = prompt.onCancel) }
 * ```
 */
@Composable
fun PinSheet(title: String, message: String?, onEntered: (String) -> Unit, onDismiss: () -> Unit) {
    GlassSheet(onDismiss, size = PanelSize.Medium) {
        var digits by remember { mutableStateOf("") }
        val ink = LocalGlassColors.current.onGlass
        val firstKey = remember { FocusRequester() }
        Column(
            Modifier.onPreviewKeyEvent { event ->
                if (event.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                val digit = DigitKeys[event.key]
                when {
                    digit != null -> { digits = typed(digits, digit, onEntered); true }
                    event.key == Key.Backspace || event.key == Key.Delete -> { digits = digits.dropLast(1); true }
                    else -> false
                }
            },
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(title, style = MaterialTheme.typography.headlineSmall, color = ink)
            message?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = ink.copy(alpha = 0.85f)) }
            Spacer(Modifier.height(20.dp))
            PinDots(filled = digits.length, ink = ink)
            Spacer(Modifier.height(24.dp))
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                PadRows.forEach { row ->
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        row.forEach { key ->
                            when (key) {
                                "" -> Spacer(Modifier.size(PadKeySize))
                                DELETE -> PadKey(key, onClick = { digits = digits.dropLast(1) })
                                else -> PadKey(key, onClick = { digits = typed(digits, key.single(), onEntered) }, modifier = if (key == "1") Modifier.focusRequester(firstKey) else Modifier)
                            }
                        }
                    }
                }
            }
        }
        SideEffect(Unit) { runCatching { firstKey.requestFocus() } }
    }
}

private val PadKeySize = 56.dp

/** [filled] of [PIN_LENGTH] dots filled. */
@Composable
private fun PinDots(filled: Int, ink: Color) {
    Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
        repeat(PIN_LENGTH) { index ->
            Box(
                Modifier
                    .size(16.dp)
                    .border(2.dp, ink, CircleShape)
                    .background(if (index < filled) ink else Color.Transparent, CircleShape),
            )
        }
    }
}

/** One key: white with black text when focused, faint glass otherwise. */
@Composable
private fun PadKey(label: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Surface(
        onClick = onClick,
        modifier = modifier.size(PadKeySize),
        shape = ClickableSurfaceDefaults.shape(RoundedCornerShape(14.dp)),
        scale = ClickableSurfaceDefaults.scale(focusedScale = 1.08f),
        colors = ClickableSurfaceDefaults.colors(
            containerColor = Color.White.copy(alpha = 0.1f),
            contentColor = Color.White,
            focusedContainerColor = Color.White,
            focusedContentColor = Color.Black,
        ),
    ) {
        Box(Modifier.size(PadKeySize), contentAlignment = Alignment.Center) {
            Text(label, style = MaterialTheme.typography.titleLarge)
        }
    }
}

/** The digits after typing [digit]. The last one gives the whole PIN to [onEntered] and starts over. */
private fun typed(digits: String, digit: Char, onEntered: (String) -> Unit): String {
    val now = digits + digit
    if (now.length < PIN_LENGTH) return now
    onEntered(now)
    return ""
}
