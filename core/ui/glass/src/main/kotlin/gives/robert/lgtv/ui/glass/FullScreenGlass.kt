package gives.robert.lgtv.ui.glass

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.HazeState

/**
 * A glass layer over the whole screen, blurring the background by [blurRadius], with [content] on top.
 *
 * Glass in [content] sits on this layer, so it blurs the layer, not the sharp picture under it.
 * Pass the [HazeState] [content] receives to that glass:
 * - Android 13+: the layer is itself a Haze source, so glass on top blurs the blurred layer live.
 * - Android 12 and older: glass frosts the background picture, so for [content] the picture
 *   becomes the blurred one.
 */
@Composable
fun FullScreenGlass(
    input: HazeInput,
    blurRadius: Dp,
    tint: Color,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.(HazeState) -> Unit,
) {
    val layerState = remember { HazeState() }
    Box(modifier.fillMaxSize()) {
        Box(
            Modifier
                .fillMaxSize()
                .hazeSource(state = layerState)
                .hazeGlass(input, GlassStyle.regular.then { tint(tint); blurRadius(blurRadius) }),
        )
        val blurred = if (HazeGlassSupported) null else rememberBlurredBackground(blurRadius)
        if (blurred != null) {
            ProvideGlassBackground(blurred) { content(layerState) }
        } else {
            content(layerState)
        }
    }
}
