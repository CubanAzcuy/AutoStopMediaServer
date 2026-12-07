package gives.robert.lgtv.ui.glass

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.node.GlobalPositionAwareModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.unit.IntSize

/**
 * Where a glass background picture is drawn on screen, for one that doesn't fill the window, e.g.
 * a card's own picture. Glass on Android 12 and older fakes its blur from a blurred copy of the
 * picture (see [ProvideGlassBackground]); it needs to know where the picture is to show the right
 * patch of it. Without a frame it assumes the picture fills the window (the screen background).
 *
 * ```
 * val frame = rememberGlassFrame()
 * RemoteImage(url, …, modifier = Modifier.fillMaxSize().hazeSource(cardHaze).glassFrame(frame))
 * ProvideGlassBackground(cardBitmap, frame) {
 *     GlassCard(hazeState = cardHaze) { … }   // blurs the card's picture, on every Android
 * }
 * ```
 * The picture is assumed drawn like ContentScale.Crop (filling the frame, centred).
 */
@Stable
class GlassFrame {
    /**
     * The picture's size in pixels; null until laid out. State, read in composition: it sets the
     * blur's scale, and changes only when the picture is resized (not when it moves).
     */
    internal var size: IntSize? by mutableStateOf(null)

    /**
     * The picture's top-left in the window. Not state: it changes on every scroll, and glass reads
     * it only while drawing (it redraws itself when it moves), so moving never recomposes.
     */
    internal var topLeft: Offset = Offset.Zero
}

@Composable
fun rememberGlassFrame(): GlassFrame = remember { GlassFrame() }

/** On the picture glass blurs: keeps [frame] up to date with where it is on screen. */
fun Modifier.glassFrame(frame: GlassFrame): Modifier = this then GlassFrameElement(frame)

/** The frame of the [LocalGlassBackground] picture; null = the picture fills the window. */
internal val LocalGlassFrame = staticCompositionLocalOf<GlassFrame?> { null }

private data class GlassFrameElement(val frame: GlassFrame) : ModifierNodeElement<GlassFrameNode>() {
    override fun create() = GlassFrameNode(frame)

    override fun update(node: GlassFrameNode) {
        node.frame = frame
    }
}

private class GlassFrameNode(var frame: GlassFrame) : Modifier.Node(), GlobalPositionAwareModifierNode {
    override fun onGloballyPositioned(coordinates: LayoutCoordinates) {
        // Position and size, not boundsInWindow: that clips to the window, which would be wrong
        // for a card partly off screen.
        frame.topLeft = coordinates.positionInWindow()
        if (frame.size != coordinates.size) frame.size = coordinates.size
    }
}
