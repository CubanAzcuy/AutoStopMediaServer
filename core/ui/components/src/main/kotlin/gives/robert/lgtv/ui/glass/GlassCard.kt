package gives.robert.lgtv.ui.glass

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.HazeState

/**
 * A glass card: blurred background, tint from the background's colours, rounded corners, and
 * its [content] stacked in a column. Size it with [modifier] (e.g. `fillMaxWidth()`).
 * Fields and buttons inside should be the non-blurring kind, like [GlassTextField].
 *
 * How see-through it is: [tintAlpha] is how much colour sits over the blur (0 = blur only, no
 * tint; null = the default, 0.16 on dark backgrounds and 0.3 on light). [blurRadius] is how
 * much the background behind it is blurred (0.dp = clear glass, just the tint and edge).
 *
 * ```
 * GlassCard(hazeState, tintAlpha = 0.05f, blurRadius = 8.dp) { … }   // light, very see-through
 * ```
 *
 * [tint]: the colour over the blur, replacing the default (and [tintAlpha]). The default lightens
 * glass on a dark picture, which can wash out white text over a bright patch; for a panel of text
 * over a photo, use the darker shade, which keeps white text readable on any picture:
 * ```
 * GlassCard(hazeState, tint = LocalGlassColors.current.shade(0.55f)) { Text(title, color = onGlass) }
 * ```
 */
@Composable
fun GlassCard(
    hazeState: HazeState,
    modifier: Modifier = Modifier,
    horizontalAlignment: Alignment.Horizontal = Alignment.Start,
    spacing: Dp = 20.dp,
    contentPadding: Dp = 28.dp,
    tintAlpha: Float? = null,
    blurRadius: Dp = 12.dp,
    borderAlpha: Float = 0.2f,
    shape: RoundedCornerShape = GlassCardShape,
    tint: Color? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val input = remember(hazeState) { HazeInput.Sources(hazeState) }
    val dark = backgroundIsDark()
    val glassColors = LocalGlassColors.current
    Column(
        modifier = modifier
            .hazeGlass(
                input = input,
                style = GlassStyle.regular.then {
                    shape(shape)
                    tint(tint ?: glassColors.tint(tintAlpha ?: if (dark) 0.16f else 0.3f))
                    blurRadius(blurRadius)
                    border(1.dp, Color.White.copy(alpha = borderAlpha))
                },
            )
            .padding(contentPadding),
        verticalArrangement = Arrangement.spacedBy(spacing),
        horizontalAlignment = horizontalAlignment,
        content = content,
    )
}

val GlassCardShape = RoundedCornerShape(28.dp)
