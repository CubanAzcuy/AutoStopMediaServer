package gives.robert.lgtv.ui.glass

import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.HazeState
import dev.chrisbanes.haze.glass.GlassOptics
import dev.chrisbanes.haze.glass.OpticalSizeValue
import dev.chrisbanes.haze.glass.GlassStyle as HazeGlassStyle
import dev.chrisbanes.haze.glass.hazeGlass as hazeGlassNative
import dev.chrisbanes.haze.glass.hazeGlassContainer as hazeGlassContainerNative
import dev.chrisbanes.haze.hazeSource as hazeSourceNative

/*
 * Haze glass that works back to Android 9. Same names as Haze, so code reads like normal Haze:
 *
 *   Box {
 *       Image(poster, Modifier.hazeSource(hazeState))              // ONLY the background is the source
 *       Box(Modifier.hazeGlass(HazeInput.Sources(hazeState), GlassStyle.regular.then { blurRadius(12.dp) }))
 *   }
 *
 * Keep glass beside the source, not inside it: with hazeSource on a box that also holds the
 * glass, Haze's glass barely blurs (seen on Android 16). BackgroundImage sets this up for you.
 *
 * The glass is the only blur. How it blurs depends on the Android version:
 *
 *   Android 13+  (API 33+)   Haze's glass shader blurs whatever is behind it, live.
 *   Android ≤12  (API ≤32)   No live blur is possible (Haze's blur needs 12, its glass shader 13),
 *                            so frostedGlass draws a blurred copy of the background picture
 *                            (from ProvideGlassBackground) at the same blurRadius.
 */

/** Android 13 (API 33) added the shaders Haze's glass needs. Below that, glass uses [frostedGlass]. */
val HazeGlassSupported: Boolean
    get() = Build.VERSION.SDK_INT >= 33

/**
 * Same DSL as Haze's GlassStyle (`GlassStyle.regular.then { shape(); tint(); ... }`).
 * On Android 13+ it becomes Haze's style. Below that, [frostedGlass] reads the same values.
 */
class GlassStyle private constructor(
    internal val shape: RoundedCornerShape,
    internal val tint: Color,
    internal val blurRadius: Dp,
    internal val borderWidth: Dp,
    internal val borderColor: Color,
) {
    fun then(block: Builder.() -> Unit): GlassStyle {
        val builder = Builder(shape, tint, blurRadius, borderWidth, borderColor)
        builder.block()
        return GlassStyle(builder.shape, builder.tint, builder.blurRadius, builder.borderWidth, builder.borderColor)
    }

    class Builder internal constructor(
        internal var shape: RoundedCornerShape,
        internal var tint: Color,
        internal var blurRadius: Dp,
        internal var borderWidth: Dp,
        internal var borderColor: Color,
    ) {
        fun shape(shape: RoundedCornerShape) {
            this.shape = shape
        }

        fun tint(color: Color) {
            this.tint = color
        }

        /** Haze's optics(GlassOptics) takes a full options object; here only the blur radius is exposed. */
        fun blurRadius(radius: Dp) {
            this.blurRadius = radius
        }

        /** Border drawn on both paths, over the glass. */
        fun border(width: Dp, color: Color) {
            this.borderWidth = width
            this.borderColor = color
        }
    }

    companion object {
        val regular: GlassStyle = GlassStyle(
            shape = RoundedCornerShape(0.dp),
            tint = Color.Black.copy(alpha = 0.08f),
            blurRadius = 12.dp,
            borderWidth = 0.dp,
            borderColor = Color.Transparent,
        )
    }

    internal fun toHaze(): HazeGlassStyle = HazeGlassStyle.regular.then {
        shape(shape)
        optics(GlassOptics.regular.copy(blurRadius = OpticalSizeValue.Fixed(blurRadius)))
        // The tint is drawn by the wrapper on top. Haze's shader tint barely shows, so the two paths looked different.
        tint(Color.Transparent)
    }
}

/** Same signature as Haze's Modifier.hazeGlass(input, style). */
@Composable
fun Modifier.hazeGlass(input: HazeInput, style: GlassStyle): Modifier =
    if (HazeGlassSupported) {
        // Android 13+: Haze blurs live; the tint and border are drawn on top.
        this.hazeGlassNative(input = input, style = style.toHaze())
            .background(style.tint, style.shape)
            .then(
                if (style.borderWidth > 0.dp) Modifier.border(style.borderWidth, style.borderColor, style.shape)
                else Modifier
            )
    } else {
        // Android 12 and older: a blurred copy of the background picture, at the same radius.
        this.frostedGlass(
            shape = style.shape,
            tint = style.tint,
            blurRadius = style.blurRadius,
            borderWidth = style.borderWidth,
            borderColor = style.borderColor,
        )
    }

/** Same name as Haze's Modifier.hazeGlassContainer(). A no-op on the fallback. */
fun Modifier.hazeGlassContainer(): Modifier =
    if (HazeGlassSupported) this.hazeGlassContainerNative() else this

/**
 * Same name as Haze's Modifier.hazeSource(state): marks what glass blurs. On Android 12 and older
 * nothing reads it (glass uses the blurred copy), so it's a no-op there and skips recording the
 * screen into an extra layer.
 */
fun Modifier.hazeSource(state: HazeState): Modifier =
    if (HazeGlassSupported) this.hazeSourceNative(state = state) else this
