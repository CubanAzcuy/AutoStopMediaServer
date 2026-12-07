package gives.robert.lgtv.ui.badge

import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** Common Sense Media's green. */
val CommonSenseGreen = Color(0xFF34A853)

/** The mark when the age is your own, set over Common Sense's. */
val OwnAgeRed = Color(0xFFE5483B)

/** The ring's gap, where the check's long stroke leaves it (degrees, 0 = 3 o'clock, clockwise). */
private const val GAP_START_DEGREES = -25f
private const val RING_SWEEP_DEGREES = 315f

/**
 * Common Sense Media's mark: a ring, open at the top right, with a check through the gap.
 * [checkColor]: white on a dark background, dark on a light one. [ringColor]: their green, or
 * [OwnAgeRed] when the age shown is your own.
 */
@Composable
fun CommonSenseMark(modifier: Modifier = Modifier, size: Dp = 22.dp, checkColor: Color = Color.White, ringColor: Color = CommonSenseGreen) {
    Spacer(
        modifier
            .size(size)
            .drawWithCache {
                val side = this.size.minDimension
                val stroke = side * 0.1f
                val radius = side * 0.36f
                val center = Offset(side * 0.47f, side * 0.54f)
                // The check: a short stroke down to the corner, a long one up through the gap.
                val check = Path().apply {
                    moveTo(side * 0.33f, side * 0.50f)
                    lineTo(side * 0.48f, side * 0.65f)
                    lineTo(side * 0.88f, side * 0.18f)
                }
                onDrawBehind {
                    drawArc(
                        color = ringColor,
                        startAngle = GAP_START_DEGREES,
                        sweepAngle = RING_SWEEP_DEGREES,
                        useCenter = false,
                        topLeft = Offset(center.x - radius, center.y - radius),
                        size = Size(radius * 2, radius * 2),
                        style = Stroke(width = stroke),
                    )
                    drawPath(check, checkColor, style = Stroke(width = stroke, cap = StrokeCap.Round, join = StrokeJoin.Round))
                }
            },
    )
}
