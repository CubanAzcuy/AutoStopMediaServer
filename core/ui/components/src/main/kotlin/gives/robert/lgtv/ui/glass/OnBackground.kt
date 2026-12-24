package gives.robert.lgtv.ui.glass

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextOverflow

/**
 * The colour for text drawn straight on the background (no glass behind it): white on a dark
 * background, black on a light one. Follows the background as it changes (e.g. the backdrop
 * following focus), fading over the same 450 ms as the background's crossfade.
 *
 * ```
 * Text("Latest", color = onBackgroundColor())
 * ```
 *
 * Text on glass (buttons, panels) uses `LocalGlassColors.current.onGlass` instead, which stays white.
 */
@Composable
fun onBackgroundColor(): Color = rememberOnBackgroundColor().value

/**
 * [onBackgroundColor] for a list's cards: call it once for the whole list and draw their text with [OnBackgroundText].
 * The fade then only redraws the text; the plain colour would recompose every card on every frame of it, and it runs
 * each time focus moves to a card with another picture.
 */
@Composable
fun rememberOnBackgroundColor(): State<Color> =
    animateColorAsState(LocalGlassColors.current.onBackground, animationSpec = tween(450), label = "onBackground")

/** Text straight on the background in [ink], which is read only while drawing. */
@Composable
fun OnBackgroundText(
    text: String,
    ink: State<Color>,
    style: TextStyle,
    modifier: Modifier = Modifier,
    alpha: Float = 1f,
    maxLines: Int = Int.MAX_VALUE,
) {
    BasicText(
        text,
        modifier = modifier,
        style = style,
        overflow = TextOverflow.Ellipsis,
        maxLines = maxLines,
        color = { ink.value.copy(alpha = alpha) },
    )
}
