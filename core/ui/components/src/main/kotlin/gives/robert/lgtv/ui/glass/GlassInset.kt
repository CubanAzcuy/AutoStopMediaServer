package gives.robert.lgtv.ui.glass

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.innerShadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.unit.dp

/**
 * Makes a box look pressed into the glass it sits on (e.g. inside a [GlassCard]): a darker fill,
 * a soft inner shadow even on every side (so square boxes stay square), and a thin edge. Put it
 * before the box's padding.
 *
 * ```
 * Box(Modifier.size(56.dp).glassInset()) { Text("7") }       // one code character
 * ```
 *
 * [depth] 0..1 scales the darkness and shadow: ~0.5 subtle, 1 the default, more for a deep well.
 */
@Composable
fun Modifier.glassInset(
    shape: Shape = GlassInsetShape,
    depth: Float = 1f,
): Modifier {
    val colors = LocalGlassColors.current
    return this
        .clip(shape)
        // Darker than the glass around it, tinted by the background's own colour.
        .background(colors.shade(0.28f * depth))
        // The rim's shadow into the well, the same on every side.
        .innerShadow(
            shape,
            Shadow(
                radius = 5.dp,
                color = Color.Black.copy(alpha = 0.3f * depth),
            ),
        )
        // A thin, even edge.
        .border(1.dp, Color.White.copy(alpha = 0.14f * depth), shape)
}

val GlassInsetShape = RoundedCornerShape(2.dp)
