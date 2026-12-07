package gives.robert.lgtv.ui.glass

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import dev.chrisbanes.haze.HazeInput

/**
 * The glass pill behind a selectable item (tray tabs, segments, chips).
 *
 * - Selected: a soft pill with a brighter edge. Selected and focused together shows this one too.
 * - Focused (highlighted): a fainter fill, no edge.
 * - Neither: nothing.
 *
 * Focus never changes the selection; only a click (OK) does.
 */
@Composable
fun Modifier.glassPill(
    input: HazeInput,
    selected: Boolean,
    focused: Boolean,
    shape: RoundedCornerShape = GlassPillShape,
): Modifier {
    val dark = backgroundIsDark()
    val glassColors = LocalGlassColors.current
    return when {
        selected -> hazeGlass(
            input = input,
            style = GlassStyle.regular.then {
                shape(shape)
                tint(glassColors.tint(if (dark) 0.22f else 0.22f))
                blurRadius(8.dp)
                border(1.dp, Color.White.copy(alpha = 0.5f))
            },
        )
        focused -> hazeGlass(
            input = input,
            style = GlassStyle.regular.then {
                shape(shape)
                tint(glassColors.tint(if (dark) 0.12f else 0.14f))
                blurRadius(8.dp)
            },
        )
        else -> this
    }
}

val GlassPillShape = RoundedCornerShape(14.dp)
