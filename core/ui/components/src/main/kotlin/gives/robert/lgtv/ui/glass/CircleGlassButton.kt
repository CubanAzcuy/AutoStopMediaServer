package gives.robert.lgtv.ui.glass

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandHorizontally
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkHorizontally
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.HazeState

/**
 * A small round glass button around any [icon] content. When focused it grows to wrap the icon and
 * [label]; the icon stays put and the label slides out beside it.
 * [labelBeforeIcon] puts the label on the left. [animate] = false snaps the change.
 *
 * ```
 * CircleGlassButton(label = "Menu", hazeState = hazeState, onClick = {}) { MenuIcon() }
 * CircleGlassButton(label = "Next", hazeState = hazeState, onClick = {}) { CircleIcon.Next.Glyph() }
 * ```
 */
@Composable
fun CircleGlassButton(
    label: String,
    hazeState: HazeState,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    animate: Boolean = true,
    labelBeforeIcon: Boolean = false,
    icon: @Composable () -> Unit,
) {
    var focused by remember { mutableStateOf(false) }
    val input = remember(hazeState) { HazeInput.Sources(hazeState) }
    val dark = backgroundIsDark()
    val glassColors = LocalGlassColors.current
    val scheme = LocalGlassColors.current
    val size = 40.dp
    val shape = RoundedCornerShape(size / 2)

    Row(
        modifier = modifier
            .height(size)
            .defaultMinSize(minWidth = size)
            .clip(shape)
            .onFocusChanged { focused = it.isFocused }
            .clickable(onClick = onClick)
            .hazeGlass(
                input = input,
                style = GlassStyle.regular.then {
                    shape(shape)
                    tint(glassColors.tint(if (dark) 0.2f else 0.45f))
                    blurRadius(6.dp)
                    border(1.dp, Color.White.copy(alpha = if (focused) 0.5f else 0.3f))
                },
            )
            .padding(horizontal = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        val labelContent: @Composable () -> Unit = {
            AnimatedVisibility(
                visible = focused && label.isNotEmpty(),
                enter = expandHorizontally(tween(if (animate) 200 else 0)) + fadeIn(tween(if (animate) 200 else 0)),
                exit = shrinkHorizontally(tween(if (animate) 160 else 0)) + fadeOut(tween(if (animate) 120 else 0)),
            ) {
                Text(
                    text = label,
                    maxLines = 1,
                    modifier = Modifier.padding(
                        start = if (labelBeforeIcon) 0.dp else 8.dp,
                        end = if (labelBeforeIcon) 8.dp else 0.dp,
                    ),
                    style = MaterialTheme.typography.labelLarge,
                    color = scheme.onGlass,
                )
            }
        }
        if (labelBeforeIcon) {
            labelContent()
            icon()
        } else {
            icon()
            labelContent()
        }
    }
}
