package gives.robert.lgtv.ui.glass

import android.graphics.Bitmap
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.remember
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.lerp
import kotlin.math.roundToInt

/**
 * Tells the glass in [content] which picture is behind it, and sets the glass and text colours
 * from that picture ([GlassColors]).
 *
 * Glass needs the picture only on Android 12 and older, which can't blur live: there, glass draws
 * a blurred copy of [image] instead (see [hazeGlass]). On Android 13+ the picture is only used for
 * its colours.
 *
 * [frame]: where [image] is drawn, for a picture that doesn't fill the window (e.g. a card's own
 * picture; see [GlassFrame]). Null = it fills the window, like the screen background.
 *
 * A null [image] means "no picture yet" (e.g. a card's picture still loading): glass in [content]
 * is tint only on older Android, rather than blurring whatever picture is further up, and the
 * colours stay as they are. Passing the picture once it's loaded keeps [content] in place.
 */
@Composable
fun ProvideGlassBackground(image: ImageBitmap?, frame: GlassFrame? = null, content: @Composable () -> Unit) {
    // Shared across screens: the same picture keeps its colours and blurred copies (~50 ms each on the SHIELD).
    val background = remember(image) { image?.let { GlassBackground.forImage(it) } }
    CompositionLocalProvider(
        LocalGlassBackground provides background,
        LocalGlassColors provides (background?.colors ?: LocalGlassColors.current),
        LocalGlassFrame provides frame,
        content = content,
    )
}

/** The picture behind the glass, set by [ProvideGlassBackground]. */
@Stable
class GlassBackground internal constructor(val image: ImageBitmap) {
    val colors: GlassColors = image.sampleColors()

    // Concurrent: element glass blurs on a background thread while composition reads the cache.
    private val blurredCopies = java.util.concurrent.ConcurrentHashMap<Int, ImageBitmap>()

    /** The copy blurred by [radius], if it's already been made; never blurs. */
    internal fun cachedBlur(radius: Float): ImageBitmap? = blurredCopies[radius.roundToInt()]

    /**
     * Android 12 and older only: [image] blurred by [radius] image pixels. Every glass element with
     * the same blur shares one copy, so a screen of buttons blurs the picture once per radius.
     */
    internal fun blurredCopy(radius: Float): ImageBitmap =
        blurredCopies.getOrPut(radius.roundToInt()) { image.blurred(radius) }

    internal companion object {
        /** The last few pictures, most recently used last. */
        private val recent = object : LinkedHashMap<ImageBitmap, GlassBackground>(8, 0.75f, true) {
            override fun removeEldestEntry(eldest: MutableMap.MutableEntry<ImageBitmap, GlassBackground>) = size > 4
        }

        fun forImage(image: ImageBitmap): GlassBackground = recent.getOrPut(image) { GlassBackground(image) }
    }
}

/**
 * The picture behind the glass, or null if none was provided (glass is then tint only on old Android).
 * Not static: it changes as focus moves, and only what reads it should be redrawn for that.
 */
val LocalGlassBackground = compositionLocalOf<GlassBackground?> { null }

/**
 * Colours that follow the picture behind the glass: a dark picture gets light glass, a light
 * picture dark glass. Text stays white.
 */
@Immutable
class GlassColors(
    val isDark: Boolean,
    val average: Color = Color(0xFF1E1F23),
    /** The 5x5 grid of colours as ARGB ints, row by row. */
    val grid: IntArray = IntArray(25) { 0xFF1E1F23.toInt() },
) {
    /** Text on glass: always white (glass that holds text is darkened with [shade]). */
    val onGlass: Color = Color.White

    /**
     * Text drawn straight on the picture, with no glass behind it (row titles, screen headers):
     * white on a dark picture, black on a light one. In Compose use `onBackgroundColor()` (core/ui/components),
     * which fades between the two along with the background.
     */
    val onBackground: Color get() = if (isDark) Color.White else Color.Black

    /**
     * Glass tint with a hint of the picture: 80% white on a dark picture (80% black on a light one),
     * 20% the picture's average colour. As strong as plain white/black glass, but it takes on the picture's hue.
     */
    fun tint(alpha: Float): Color = lerp(average, if (isDark) Color.White else Color.Black, 0.8f).copy(alpha = alpha)

    /** A darker tint in the picture's colour, for glass that holds text: white text stays readable on any picture. */
    fun shade(alpha: Float): Color = lerp(average, Color.Black, 0.5f).copy(alpha = alpha)

    /** The 5×5 colour [grid] as a tiny image. Drawn stretched with smooth filtering it's a soft colour field. */
    fun gridImage(): ImageBitmap = Bitmap.createBitmap(grid, 5, 5, Bitmap.Config.ARGB_8888).asImageBitmap()
}

/** The [GlassColors] for the picture on screen. Dark until a picture is provided. Not static, as [LocalGlassBackground]. */
val LocalGlassColors = compositionLocalOf { GlassColors(isDark = true) }

/** Whether the picture behind the glass is dark. */
@Composable
fun backgroundIsDark(): Boolean = LocalGlassColors.current.isDark
