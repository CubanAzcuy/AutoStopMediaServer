package gives.robert.lgtv.ui.glass

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.layout.layout
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import androidx.compose.ui.unit.dp

/**
 * Where you are in a short flow: one dot per step. Done steps are solid, the [current] one
 * stretches into a pill, and steps still to come are faint. Not focusable; it only shows progress.
 *
 * ```
 * StepDots(count = 3, current = 1)   // ● ━━ ○
 * ```
 */
@Composable
fun StepDots(
    count: Int,
    current: Int,
    modifier: Modifier = Modifier,
    dotSize: Dp = StepDotsDefaults.DotSize,
    currentWidth: Dp = StepDotsDefaults.CurrentWidth,
    spacing: Dp = StepDotsDefaults.Spacing,
) {
    val colors = LocalGlassColors.current
    Row(
        modifier = modifier.semantics { contentDescription = "Step ${current + 1} of $count" },
        horizontalArrangement = Arrangement.spacedBy(spacing),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        repeat(count) { index ->
            // Width and colour are read while measuring and drawing, not composing, so a step
            // change animates without recomposing the dots.
            val width = animateDpAsState(
                targetValue = if (index == current) currentWidth else dotSize,
                animationSpec = tween(260),
                label = "StepDotWidth",
            )
            val color = animateColorAsState(
                targetValue = when {
                    index == current -> colors.onGlass
                    index < current -> colors.onGlass.copy(alpha = 0.7f)
                    else -> colors.onGlass.copy(alpha = 0.25f)
                },
                animationSpec = tween(260),
                label = "StepDotColor",
            )
            Spacer(
                Modifier
                    .layout { measurable, constraints ->
                        val dotWidth = constraints.constrainWidth(width.value.roundToPx())
                        val dotHeight = constraints.constrainHeight(dotSize.roundToPx())
                        val placeable = measurable.measure(Constraints.fixed(dotWidth, dotHeight))
                        layout(dotWidth, dotHeight) { placeable.place(0, 0) }
                    }
                    .clip(CircleShape)
                    .drawBehind { drawRect(color.value) },
            )
        }
    }
}

object StepDotsDefaults {
    val DotSize: Dp = 8.dp
    val CurrentWidth: Dp = 24.dp
    val Spacing: Dp = 8.dp
}
