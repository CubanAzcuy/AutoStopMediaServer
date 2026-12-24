package gives.robert.lgtv.ui.glass

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.unit.dp

/*
 * Icons drawn in code, so no icon library is needed. Each is its own composable, sized
 * [GlassIconSize] unless the caller's modifier sets a size, and coloured for text on glass by default.
 */

val GlassIconSize = 16.dp

/** The named icons, for picking one by value. [Glyph] draws it. */
enum class CircleIcon { Menu, Previous, PlayPause, Next, Search, Mic, Settings }

/** Draws this icon. PlayPause draws play; use [PlayPauseIcon] directly to morph it. */
@Composable
fun CircleIcon.Glyph(modifier: Modifier = Modifier, color: Color = LocalGlassColors.current.onGlass) {
    when (this) {
        CircleIcon.Menu -> MenuIcon(modifier, color)
        CircleIcon.Previous -> SkipIcon(forward = false, modifier, color)
        CircleIcon.PlayPause -> PlayPauseIcon(morph = 0f, modifier, color)
        CircleIcon.Next -> SkipIcon(forward = true, modifier, color)
        CircleIcon.Search -> SearchIcon(modifier, color)
        CircleIcon.Mic -> MicIcon(modifier, color)
        CircleIcon.Settings -> GearIcon(modifier, color)
    }
}

/** Three horizontal lines. */
@Composable
fun MenuIcon(modifier: Modifier = Modifier, color: Color = LocalGlassColors.current.onGlass) {
    Canvas(modifier.size(GlassIconSize)) {
        listOf(0.25f, 0.5f, 0.75f).forEach { fraction ->
            drawLine(color, Offset(0f, size.height * fraction), Offset(size.width, size.height * fraction), strokeWidth = stroke(), cap = StrokeCap.Round)
        }
    }
}

/**
 * Skip arrow: a triangle pointing at a bar. Next and Previous are the same drawing;
 * Previous is Next mirrored left-to-right.
 */
@Composable
fun SkipIcon(forward: Boolean, modifier: Modifier = Modifier, color: Color = LocalGlassColors.current.onGlass) {
    Spacer(
        modifier.size(GlassIconSize).drawWithCache {
            // Drawn as "next": triangle from 5% to 75% of the width pointing right, bar at 90%.
            val arrow = triangle(left = size.width * 0.05f, right = size.width * 0.75f, height = size.height)
            onDrawBehind {
                scale(scaleX = if (forward) 1f else -1f, scaleY = 1f) {
                    drawPath(arrow, color)
                    drawLine(color, Offset(size.width * 0.9f, 0f), Offset(size.width * 0.9f, size.height), strokeWidth = stroke(), cap = StrokeCap.Round)
                }
            }
        },
    )
}

/**
 * Play that morphs into pause. [morph] 0 = play, 1 = pause.
 *
 * Both states are two four-point shapes. As play, the first is a triangle (two points share the tip)
 * and the second is collapsed onto the tip. As pause, they are the two bars. Each point slides in a
 * straight line between the two, so the shapes blend instead of popping.
 */
@Composable
fun PlayPauseIcon(morph: Float, modifier: Modifier = Modifier, color: Color = LocalGlassColors.current.onGlass) {
    PlayPauseIcon(morph = { morph }, modifier = modifier, color = color)
}

/**
 * [PlayPauseIcon] reading [morph] only while drawing. Pass an animated value as a lambda
 * (`{ morph.value }`) so the animation redraws the icon without recomposing anything.
 */
@Composable
fun PlayPauseIcon(morph: () -> Float, modifier: Modifier = Modifier, color: Color = LocalGlassColors.current.onGlass) {
    // Two paths reused every frame (rewound, not reallocated) while the shapes morph.
    val first = remember { Path() }
    val second = remember { Path() }
    Canvas(modifier.size(GlassIconSize)) {
        val progress = morph().coerceIn(0f, 1f)
        first.rewind()
        first.morphQuad(PlayFirst, PauseFirst, progress, size)
        second.rewind()
        second.morphQuad(PlaySecond, PauseSecond, progress, size)
        drawPath(first, color)
        drawPath(second, color)
    }
}

// The four corners (x, y as fractions of the icon) of each shape, as play and as pause. The play
// tip (0.88, 0.5) is optically centred: the triangle's visual centre sits on the icon's centre.
private val PlayFirst = floatArrayOf(0.18f, 0f, 0.88f, 0.5f, 0.88f, 0.5f, 0.18f, 1f)
private val PauseFirst = floatArrayOf(0.2f, 0f, 0.44f, 0f, 0.44f, 1f, 0.2f, 1f)
private val PlaySecond = floatArrayOf(0.88f, 0.5f, 0.88f, 0.5f, 0.88f, 0.5f, 0.88f, 0.5f)
private val PauseSecond = floatArrayOf(0.56f, 0f, 0.8f, 0f, 0.8f, 1f, 0.56f, 1f)

/** Adds the four-point shape [progress] of the way from [from] to [to], scaled to [size]. No allocations. */
private fun Path.morphQuad(from: FloatArray, to: FloatArray, progress: Float, size: Size) {
    for (corner in 0 until 4) {
        val pointX = (from[corner * 2] + (to[corner * 2] - from[corner * 2]) * progress) * size.width
        val pointY = (from[corner * 2 + 1] + (to[corner * 2 + 1] - from[corner * 2 + 1]) * progress) * size.height
        if (corner == 0) moveTo(pointX, pointY) else lineTo(pointX, pointY)
    }
    close()
}

/** Magnifying glass. */
@Composable
fun SearchIcon(modifier: Modifier = Modifier, color: Color = LocalGlassColors.current.onGlass) {
    Canvas(modifier.size(GlassIconSize)) {
        val iconWidth = size.width
        drawCircle(color, radius = iconWidth * 0.3f, center = Offset(iconWidth * 0.42f, size.height * 0.42f), style = Stroke(stroke()))
        drawLine(color, Offset(iconWidth * 0.64f, size.height * 0.64f), Offset(iconWidth * 0.92f, size.height * 0.92f), strokeWidth = stroke(), cap = StrokeCap.Round)
    }
}

/** Gear: eight teeth around a ring. */
@Composable
fun GearIcon(modifier: Modifier = Modifier, color: Color = LocalGlassColors.current.onGlass) {
    Canvas(modifier.size(GlassIconSize)) {
        val iconWidth = size.width
        val middle = center
        // Each tooth is a short thick line from the ring outwards, rotated around the centre.
        repeat(8) { tooth ->
            rotate(degrees = tooth * 45f, pivot = middle) {
                drawLine(color, Offset(middle.x, middle.y - iconWidth * 0.3f), Offset(middle.x, middle.y - iconWidth * 0.48f), strokeWidth = iconWidth * 0.17f)
            }
        }
        drawCircle(color, radius = iconWidth * 0.29f, center = middle, style = Stroke(iconWidth * 0.14f))
    }
}

/** Microphone: capsule, stem and base. */
@Composable
fun MicIcon(modifier: Modifier = Modifier, color: Color = LocalGlassColors.current.onGlass) {
    Canvas(modifier.size(GlassIconSize)) {
        val iconWidth = size.width
        val iconHeight = size.height
        drawRoundRect(
            color,
            topLeft = Offset(iconWidth * 0.34f, iconHeight * 0.05f),
            size = Size(iconWidth * 0.32f, iconHeight * 0.55f),
            cornerRadius = CornerRadius(iconWidth * 0.16f),
            style = Stroke(stroke()),
        )
        drawLine(color, Offset(iconWidth * 0.5f, iconHeight * 0.6f), Offset(iconWidth * 0.5f, iconHeight * 0.88f), strokeWidth = stroke(), cap = StrokeCap.Round)
        drawLine(color, Offset(iconWidth * 0.3f, iconHeight * 0.92f), Offset(iconWidth * 0.7f, iconHeight * 0.92f), strokeWidth = stroke(), cap = StrokeCap.Round)
    }
}

private fun DrawScope.stroke(): Float = 2.dp.toPx()

/** Triangle [height] tall between [left] and [right], flat side on the left, point on the right at mid height. */
private fun triangle(left: Float, right: Float, height: Float): Path = Path().apply {
    moveTo(left, 0f)
    lineTo(right, height / 2)
    lineTo(left, height)
    close()
}
