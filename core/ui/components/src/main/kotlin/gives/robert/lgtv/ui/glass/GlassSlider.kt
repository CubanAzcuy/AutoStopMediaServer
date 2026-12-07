package gives.robert.lgtv.ui.glass

import android.view.KeyEvent
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.nativeKeyCode
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.HazeState

/**
 * A glass slider for the D-pad. While focused, LEFT and RIGHT move [value] by [step] within
 * [range]; UP and DOWN leave it as usual. The thumb grows when focused.
 *
 * ```
 * var blur by remember { mutableFloatStateOf(2f) }
 * GlassSlider(value = blur, onValueChange = { blur = it }, range = 0f..40f, step = 2f, hazeState = hazeState)
 * ```
 */
@Composable
fun GlassSlider(
    value: Float,
    onValueChange: (Float) -> Unit,
    range: ClosedFloatingPointRange<Float>,
    step: Float,
    hazeState: HazeState,
    modifier: Modifier = Modifier,
    width: Dp = 360.dp,
) {
    val input = remember(hazeState) { HazeInput.Sources(hazeState) }
    val dark = backgroundIsDark()
    val glassColors = LocalGlassColors.current
    var focused by remember { mutableStateOf(false) }
    val thumb by animateFloatAsState(if (focused) 1f else 0.7f, label = "SliderThumb")
    val fraction = ((value - range.start) / (range.endInclusive - range.start)).coerceIn(0f, 1f)
    val shape = RoundedCornerShape(50)

    Canvas(
        modifier
            .width(width)
            .height(36.dp)
            .clip(shape)
            .semantics { progressBarRangeInfo = ProgressBarRangeInfo(value, range) }
            .onFocusChanged { focused = it.isFocused }
            .onPreviewKeyEvent { event ->
                if (event.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                val delta = when (event.key.nativeKeyCode) {
                    KeyEvent.KEYCODE_DPAD_LEFT -> -step
                    KeyEvent.KEYCODE_DPAD_RIGHT -> step
                    else -> return@onPreviewKeyEvent false
                }
                onValueChange((value + delta).coerceIn(range.start, range.endInclusive))
                true
            }
            .focusable()
            .hazeGlass(
                input = input,
                style = GlassStyle.regular.then {
                    shape(shape)
                    tint(glassColors.tint(if (dark) 0.16f else 0.3f))
                    blurRadius(6.dp)
                    border(1.dp, Color.White.copy(alpha = if (focused) 0.55f else 0.2f))
                },
            )
            .padding(horizontal = 18.dp),
    ) {
        val trackHeight = 4.dp.toPx()
        val middleY = size.height / 2
        val thumbX = size.width * fraction
        // Track, then the filled part up to the value, then the thumb.
        drawRoundRect(Color.White.copy(alpha = 0.25f), Offset(0f, middleY - trackHeight / 2), Size(size.width, trackHeight), CornerRadius(trackHeight))
        drawRoundRect(Color.White.copy(alpha = 0.85f), Offset(0f, middleY - trackHeight / 2), Size(thumbX, trackHeight), CornerRadius(trackHeight))
        drawCircle(Color.White, radius = 10.dp.toPx() * thumb, center = Offset(thumbX, middleY))
    }
}
