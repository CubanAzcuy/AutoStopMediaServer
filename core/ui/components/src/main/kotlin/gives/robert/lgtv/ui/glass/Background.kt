package gives.robert.lgtv.ui.glass

import android.graphics.Bitmap
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import dev.chrisbanes.haze.HazeState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Generated pictures kept (about 8 MB each): the one showing and two more. */
private const val GENERATED_KEPT = 3

/** The colour field's size: small is enough (it's smooth, and drawn stretched with filtering). */
private const val FIELD_WIDTH = 192

private const val FIELD_HEIGHT = 108

/** The seed [GeometricBackground] uses by default. The app sets a new one each launch; previews and tests get 1. */
val LocalBackgroundSeed = staticCompositionLocalOf { 1 }

/**
 * A full-screen background from any [image] (a movie or show poster, a backdrop from the server,
 * or [geometricImage]), cropped to fill the screen. It isn't blurred: the only blur is in the
 * glass on top, set per component with `GlassStyle.blurRadius`.
 *
 * ```
 * BackgroundImage(poster) { hazeState ->
 *     GlassButton("Play", hazeState = hazeState, onClick = …)
 * }
 * ```
 * Pass `hazeState` to the glass components on top; it's what they blur (on Android 13+).
 * [ProvideGlassBackground] gives them the picture's colours and, on older Android, the picture to blur.
 */
@Composable
fun BackgroundImage(
    image: ImageBitmap,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.(HazeState) -> Unit,
) {
    val hazeState = remember { HazeState() }
    ProvideGlassBackground(image) {
        Box(modifier.fillMaxSize()) {
            // Only the picture is the Haze source; glass is drawn beside it, not inside it (Haze's setup).
            // A new picture fades in over the old one.
            Crossfade(targetState = image, animationSpec = tween(450), label = "BackgroundImage") { shown ->
                Image(
                    shown,
                    contentDescription = null,
                    modifier = Modifier.fillMaxSize().hazeSource(state = hazeState),
                    contentScale = ContentScale.Crop,
                )
            }
            content(hazeState)
        }
    }
}

/**
 * A soft colour field made from any [image]: its 5×5 sampled colours stretched smoothly over the
 * screen. The picture's colours without the picture, e.g. as a halo around a poster.
 */
@Composable
fun ColorFieldBackground(
    image: ImageBitmap,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.(HazeState) -> Unit,
) {
    val field = remember(image) { image.colorField() }
    BackgroundImage(field, modifier, content)
}

/** This image's 5×5 colours ([sampleColors]) blended into a smooth 16:9 image. See [ColorFieldBackground]. */
fun ImageBitmap.colorField(width: Int = 480, height: Int = 270): ImageBitmap = sampleColors().colorField(width, height)

/**
 * [BackgroundImage] with the generated picture, in [palette]'s colours. Same [seed], same layout; by
 * default the app's seed for this launch, so every screen shows the same one.
 *
 * Change [palette] to recolour it, e.g. on focus:
 * ```
 * var palette by remember { mutableStateOf(GeometricPalette.Purple) }
 * GeometricBackground(palette = palette) { hazeState ->
 *     GlassButton("Plex", hazeState, onClick = …, modifier = Modifier.onFocusChanged {
 *         if (it.isFocused) palette = GeometricPalette.Plex
 *     })
 * }
 * ```
 * A new palette is drawn off the main thread (~250 ms on the SHIELD), then crossfades in; until
 * then the old one stays up. Each seed and palette is drawn once and kept.
 */
@Composable
fun GeometricBackground(
    seed: Int = LocalBackgroundSeed.current,
    palette: GeometricPalette = GeometricPalette.Purple,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.(HazeState) -> Unit,
) {
    // First frame: what's ready (or draw it now, once). After that, new palettes are drawn in the background.
    var image by remember { mutableStateOf(GeometricImages.get(seed, palette)) }
    LaunchedEffect(seed, palette) {
        image = withContext(Dispatchers.Default) { GeometricImages.get(seed, palette) }
    }
    BackgroundImage(image, modifier, content)
}

/**
 * [GeometricBackground] that follows focus: the generated picture until a card with
 * [showsInBackdrop] is focused, then that item's colour field (from [LocalBackdrop]); back to the
 * picture when the backdrop is cleared. Drop-in for GeometricBackground.
 *
 * Always one [BackgroundImage] whose picture changes (crossfading), never a switch between two
 * backgrounds, so the screen on top isn't rebuilt and keeps its focus.
 */
@Composable
fun BackdropBackground(
    seed: Int = LocalBackgroundSeed.current,
    palette: GeometricPalette = GeometricPalette.Purple,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.(HazeState) -> Unit,
) {
    // The fallback: the same generated picture GeometricBackground shows.
    var geometric by remember { mutableStateOf(GeometricImages.get(seed, palette)) }
    LaunchedEffect(seed, palette) {
        geometric = withContext(Dispatchers.Default) { GeometricImages.get(seed, palette) }
    }
    // The focused item's colours → a small smooth image, made off the main thread. Until the new
    // one is ready the old one stays up, then BackgroundImage crossfades.
    val colors = LocalBackdrop.current?.colors
    var field by remember { mutableStateOf<ImageBitmap?>(null) }
    LaunchedEffect(colors) {
        field = colors?.let { withContext(Dispatchers.Default) { it.colorField(FIELD_WIDTH, FIELD_HEIGHT) } }
    }
    BackgroundImage(field ?: geometric, modifier, content)
}

/**
 * The generated pictures made last, one per seed and palette, the least recently used dropped past
 * [GENERATED_KEPT]. Drawing one takes ~250 ms on the SHIELD, so it's shared by every screen.
 * Call [get] early on a background thread
 * (MainActivity does for the default palette) and the first screen finds it ready. A screen that
 * will swap palettes can warm the others the same way.
 */
object GeometricImages {
    private val made = object : LinkedHashMap<Pair<Int, GeometricPalette>, ImageBitmap>(GENERATED_KEPT + 1, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Pair<Int, GeometricPalette>, ImageBitmap>) = size > GENERATED_KEPT
    }

    @Synchronized
    fun get(seed: Int, palette: GeometricPalette = GeometricPalette.Purple): ImageBitmap =
        made.getOrPut(seed to palette) { geometricImage(seed, palette) }
}
