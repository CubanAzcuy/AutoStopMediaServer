package gives.robert.lgtv.ui.glass

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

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
fun onBackgroundColor(): Color {
    val target = LocalGlassColors.current.onBackground
    return animateColorAsState(target, animationSpec = tween(450), label = "onBackground").value
}
