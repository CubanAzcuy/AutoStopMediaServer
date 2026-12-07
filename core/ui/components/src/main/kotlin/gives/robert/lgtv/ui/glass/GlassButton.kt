package gives.robert.lgtv.ui.glass

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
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
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.HazeState

/**
 * A standalone glass button. Focus lifts it and brightens the edge, without changing the glass tint.
 * It has its own click, and is not part of a group. An optional [icon] sits before the label:
 *
 * ```
 * GlassButton("Jellyfin", hazeState, onClick = { … }) {
 *     Image(painterResource(R.drawable.ic_jellyfin), contentDescription = null, Modifier.size(24.dp))
 * }
 * ```
 * To line icons up down a column of buttons, give them the same width and align the content left:
 * ```
 * GlassButton("Plex", hazeState, onClick = { … }, modifier = Modifier.width(220.dp),
 *     contentAlignment = Alignment.CenterStart, iconSpacing = 16.dp) { … }
 * ```
 */
@Composable
fun GlassButton(
    label: String,
    hazeState: HazeState,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    /** Where the icon and label sit when the button is wider than they are. CenterStart lines icons up on the left. */
    contentAlignment: Alignment = Alignment.Center,
    /** Gap between the icon and the label. */
    iconSpacing: Dp = 10.dp,
    icon: (@Composable () -> Unit)? = null,
) {
    val input = remember(hazeState) { HazeInput.Sources(hazeState) }
    val dark = backgroundIsDark()
    val shape = RoundedCornerShape(14.dp)
    var focused by remember { mutableStateOf(false) }
    val lift by animateFloatAsState(
        targetValue = if (focused) 1.03f else 1f,
        label = "GlassButtonLift-$label",
    )

    Box(
        modifier = modifier
            .graphicsLayer {
                scaleX = lift
                scaleY = lift
            }
            .shadow(
                elevation = if (focused) 6.dp else 0.dp,
                shape = shape,
                clip = false,
                ambientColor = Color(0xFF0A1030).copy(alpha = 0.35f),
                spotColor = Color(0xFF0A1030).copy(alpha = 0.35f),
            )
            .clip(shape)
            .onFocusChanged { focused = it.isFocused }
            .clickable(onClick = onClick)
            .hazeGlass(
                input = input,
                style = GlassStyle.regular.then {
                    shape(shape)
                    tint(
                        when {
                            focused -> if (dark) Color(0xFFB8C0E8).copy(alpha = 0.2f) else Color(0xFF3A4670).copy(alpha = 0.2f)
                            dark -> Color(0xFFE6E6E6).copy(alpha = 0.22f)
                            else -> Color(0xFF202020).copy(alpha = 0.36f)
                        },
                    )
                    blurRadius(if (focused) 16.dp else 6.dp)
                    border(1.dp, Color.White.copy(alpha = if (focused) 0.5f else 0.35f))
                },
            )
            .padding(horizontal = 28.dp, vertical = 12.dp),
        contentAlignment = contentAlignment,
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(iconSpacing), verticalAlignment = Alignment.CenterVertically) {
            icon?.invoke()
            Text(
                text = label,
                style = MaterialTheme.typography.labelLarge,
                color = LocalGlassColors.current.onGlass,
            )
        }
    }
}
