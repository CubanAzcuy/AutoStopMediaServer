package gives.robert.lgtv.ui

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.animateScrollBy
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import kotlinx.coroutines.launch

/** How much of what's showing one UP or DOWN moves: some of it stays, to keep your place. */
private const val SCROLL_STEP = 0.6f

/**
 * Long text read with the remote: focusable, and UP / DOWN scroll it by [scrollState]. A plain
 * `verticalScroll` doesn't move for the D-pad. At the top or bottom the key is left alone, so
 * focus can move on. Put a focusRequester before it.
 */
@Composable
fun Modifier.dpadScrollable(scrollState: ScrollState): Modifier {
    val scope = rememberCoroutineScope()
    return this
        .onPreviewKeyEvent { event ->
            if (event.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
            val direction = when (event.key) {
                Key.DirectionDown -> if (scrollState.canScrollForward) 1f else return@onPreviewKeyEvent false
                Key.DirectionUp -> if (scrollState.canScrollBackward) -1f else return@onPreviewKeyEvent false
                else -> return@onPreviewKeyEvent false
            }
            scope.launch { scrollState.animateScrollBy(direction * scrollState.viewportSize * SCROLL_STEP) }
            true
        }
        .focusable()
        .verticalScroll(scrollState)
}
