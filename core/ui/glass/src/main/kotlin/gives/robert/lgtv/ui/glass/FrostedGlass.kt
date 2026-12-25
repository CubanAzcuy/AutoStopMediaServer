package gives.robert.lgtv.ui.glass

import androidx.compose.foundation.border
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.GlobalPositionAwareModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.roundToInt

/**
 * The size of the area the background picture is drawn in, in pixels: its [GlassFrame]'s when it
 * has one (e.g. a card's picture), else the whole window. Null while a frame isn't laid out yet.
 */
@Composable
private fun backgroundAreaSize(): IntSize? {
    val frame = LocalGlassFrame.current
    return if (frame != null) frame.size else LocalWindowInfo.current.containerSize
}

/**
 * The picture is drawn cropped to fill an area of [area] (ContentScale.Crop). This is how many
 * screen pixels one pixel of [image] covers.
 */
private fun cropScale(image: ImageBitmap, area: IntSize): Float =
    maxOf(area.width / image.width.toFloat(), area.height / image.height.toFloat())

/**
 * The screen background blurred by [blurRadius], made right away (during composition). For
 * [FullScreenGlass], whose content must not change parents once shown. Element glass uses
 * [rememberBlurredBackgroundAsync] instead.
 */
@Composable
internal fun rememberBlurredBackground(blurRadius: Dp): ImageBitmap? {
    val background = LocalGlassBackground.current ?: return null
    val area = LocalWindowInfo.current.containerSize
    if (area.width < 1 || area.height < 1) return null
    val radius = with(LocalDensity.current) { blurRadius.toPx() } / cropScale(background.image, area)
    return remember(background, radius) { background.blurredCopy(radius) }
}

/**
 * The background picture blurred by [blurRadius] as it appears on screen. Blurred on a background
 * thread (a box blur takes tens of ms on the SHIELD; on the main thread, with a picture per card,
 * that froze the app), so it's null until ready, and the glass is tint only for that moment.
 * Instant when already made: each picture keeps its blurred copies.
 */
@Composable
private fun rememberBlurredBackgroundAsync(blurRadius: Dp): ImageBitmap? {
    val background = LocalGlassBackground.current ?: return null
    // Not until the frame has a size: blurring at a guessed scale would only be thrown away.
    val area = backgroundAreaSize() ?: return null
    if (area.width < 1 || area.height < 1) return null
    val radius = with(LocalDensity.current) { blurRadius.toPx() } / cropScale(background.image, area)
    background.cachedBlur(radius)?.let { return it }
    val blurred by produceState<ImageBitmap?>(null, background, radius) {
        value = withContext(Dispatchers.Default) { background.blurredCopy(radius) }
    }
    return blurred
}

/**
 * Glass for Android 12 and older, which can't blur what's behind a view live.
 *
 * It fakes the blur: it draws the part of a blurred copy of the background picture (from
 * [ProvideGlassBackground]) that sits behind this element, then the tint on top. The copy is
 * blurred by [blurRadius], the same radius Haze uses live on Android 13+, so both look alike.
 * Without a background picture (or until its copy is ready) it's tint only.
 */
@Composable
internal fun Modifier.frostedGlass(
    shape: Shape,
    tint: Color,
    blurRadius: Dp,
    borderWidth: Dp,
    borderColor: Color,
): Modifier {
    val image = LocalGlassBackground.current?.image
    val frame = LocalGlassFrame.current
    val areaSize = backgroundAreaSize()
    val scale = if (image != null && areaSize != null) cropScale(image, areaSize) else 1f
    val blurred = rememberBlurredBackgroundAsync(blurRadius)

    return this
        .clip(shape)
        .then(if (borderWidth > 0.dp) Modifier.border(borderWidth, borderColor, shape) else Modifier)
        .then(FrostedGlassElement(image, blurred, scale, frame, areaSize, tint))
}

/** Draws the blurred patch behind one element. See [FrostedGlassNode]. */
private data class FrostedGlassElement(
    val image: ImageBitmap?,
    val blurred: ImageBitmap?,
    val scale: Float,
    /** The picture's frame (its position is read while drawing); null = it fills the window. */
    val frame: GlassFrame?,
    /** The picture's area size; null = not laid out yet (tint only). */
    val areaSize: IntSize?,
    val tint: Color,
) : ModifierNodeElement<FrostedGlassNode>() {
    override fun create() = FrostedGlassNode(image, blurred, scale, frame, areaSize, tint)

    override fun update(node: FrostedGlassNode) {
        node.image = image
        node.blurred = blurred
        node.scale = scale
        node.frame = frame
        node.areaSize = areaSize
        node.tint = tint
        node.invalidateDraw()
    }
}

/**
 * Asks for its window position while drawing (no position kept in state, so nothing recomposes).
 * Moving on screen only redraws it, to show the patch now behind it.
 */
private class FrostedGlassNode(
    var image: ImageBitmap?,
    var blurred: ImageBitmap?,
    var scale: Float,
    var frame: GlassFrame?,
    var areaSize: IntSize?,
    var tint: Color,
) : Modifier.Node(), DrawModifierNode, GlobalPositionAwareModifierNode {

    private var drawnAt = Offset.Unspecified

    override fun onGloballyPositioned(coordinates: LayoutCoordinates) {
        if (coordinates.positionInWindow() != drawnAt) invalidateDraw()
    }

    override fun ContentDrawScope.draw() {
        val image = image
        val blurred = blurred
        val areaSize = areaSize
        if (image != null && blurred != null && areaSize != null) {
            val origin = requireLayoutCoordinates().positionInWindow().also { drawnAt = it }
            // The picture's area: its frame's position now (it moves with the card), or the window.
            val areaTopLeft = frame?.topLeft ?: Offset.Zero
            // Same placement as the picture (centred and cropped in its area), shifted so this
            // element shows the patch of it that's behind it.
            val drawnWidth = (image.width * scale).roundToInt()
            val drawnHeight = (image.height * scale).roundToInt()
            val left = areaTopLeft.x + (areaSize.width - drawnWidth) / 2f - origin.x
            val top = areaTopLeft.y + (areaSize.height - drawnHeight) / 2f - origin.y
            drawImage(
                blurred,
                dstOffset = IntOffset(left.roundToInt(), top.roundToInt()),
                dstSize = IntSize(drawnWidth, drawnHeight),
                filterQuality = FilterQuality.Low,
            )
        }
        drawRect(tint)
        drawContent()
    }
}
