package gives.robert.lgtv.ui.glass

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.HazeState

/** Which edge the panel slides in from. Pick it from the edge the user moved focus across. */
enum class PanelSide { Start, End }

/** Panel widths, from small to extra large. */
enum class PanelSize(val width: Dp) {
    Small(240.dp),
    Medium(320.dp),
    Large(420.dp),
    ExtraLarge(560.dp),
}

/**
 * A glass side panel that slides in from [side] and out again. Put list options and
 * [CircleGlassButton]s in [content].
 */
@Composable
fun SidePanel(
    visible: Boolean,
    side: PanelSide,
    hazeState: HazeState,
    modifier: Modifier = Modifier,
    size: PanelSize = PanelSize.Medium,
    content: @Composable ColumnScope.() -> Unit,
) {
    val input = remember(hazeState) { HazeInput.Sources(hazeState) }
    val dark = backgroundIsDark()
    val glassColors = LocalGlassColors.current
    val fromStart = side == PanelSide.Start
    val shape = if (fromStart) RoundedCornerShape(topEnd = 28.dp, bottomEnd = 28.dp) else RoundedCornerShape(topStart = 28.dp, bottomStart = 28.dp)
    AnimatedVisibility(
        visible = visible,
        enter = slideInHorizontally { if (fromStart) -it else it } + fadeIn(),
        exit = slideOutHorizontally { if (fromStart) -it else it } + fadeOut(),
        modifier = modifier.padding(vertical = 8.dp),
    ) {
        Column(
            modifier = Modifier
                .fillMaxHeight()
                .width(size.width)
                .hazeGlass(
                    input = input,
                    style = GlassStyle.regular.then {
                        shape(shape)
                        tint(glassColors.tint(if (dark) 0.16f else 0.3f))
                        blurRadius(12.dp)
                        border(1.dp, Color.White.copy(alpha = 0.2f))
                    },
                )
                .padding(24.dp),
            content = content,
        )
    }
}
