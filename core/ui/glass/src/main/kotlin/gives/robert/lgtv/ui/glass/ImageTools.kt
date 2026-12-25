package gives.robert.lgtv.ui.glass

import android.graphics.Bitmap
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.unit.IntSize
import kotlin.math.max
import kotlin.math.roundToInt

/** The most [blurred] spreads a pixel, in image pixels: already a plain colour wash. */
private const val MAX_BLUR_RADIUS = 512f

/*
 * Plain image functions, no Compose: blur any picture, sample any picture's colours.
 * They run on the CPU, so they behave the same on every Android version.
 */

/**
 * A blurred copy of this image. [radius] is in this image's pixels: roughly how far each pixel spreads.
 *
 * How: shrink the image until the blur is only ~3 pixels wide (shrinking already averages
 * neighbouring pixels), then box-blur it. The result is smaller than the original; draw it
 * stretched with smooth filtering. The cost stays about the same for any radius, so it's fine
 * to drive from a slider.
 */
fun ImageBitmap.blurred(radius: Float): ImageBitmap {
    // Written this way round so NaN returns too.
    if (!(radius >= 0.5f)) return this
    // A huge (or infinite) radius would loop for ever in boxBlur.
    val limited = radius.coerceAtMost(MAX_BLUR_RADIUS)
    val scale = (3f / limited).coerceIn(1f / 32, 1f)
    val small = scaledTo(IntSize(max(1, (width * scale).roundToInt()), max(1, (height * scale).roundToInt())))
    return small.boxBlur(radius = max(1, (limited * scale).roundToInt()), passes = 2)
}

/**
 * The image's colours: shrunk to 5×5 (each pixel the average of its patch), then averaged.
 * Glass and text use these: a dark picture gets light glass, a light picture dark glass.
 * ```
 * val colors = poster.sampleColors()
 * colors.average  // one colour for the whole picture
 * colors.grid     // 25 colours, row by row
 * colors.isDark
 * ```
 */
fun ImageBitmap.sampleColors(): GlassColors {
    val grid = IntArray(25).also { scaledTo(IntSize(5, 5)).asAndroidBitmap().getPixels(it, 0, 5, 0, 0, 5, 5) }
    val average = Color(
        red = grid.map { (it shr 16) and 0xFF }.average().toFloat() / 255f,
        green = grid.map { (it shr 8) and 0xFF }.average().toFloat() / 255f,
        blue = grid.map { it and 0xFF }.average().toFloat() / 255f,
    )
    return GlassColors(isDark = average.luminance() < 0.4f, average = average, grid = grid)
}

/** Image loaders (Coil) hand out GPU-only HARDWARE bitmaps, which can't be read; copy those first. */
/**
 * These colours' 5×5 [GlassColors.grid] blended into a smooth image: the picture's colours without
 * the picture (a backdrop made from cached colours, no image needed). Small is fine: it's smooth
 * and drawn stretched.
 *
 * Each pixel mixes the four nearest grid colours with an eased (smoothstep) weight. Plain bitmap
 * scaling blends in straight lines, which leaves visible steps and seams when a 5×5 image is
 * stretched this far.
 */
fun GlassColors.colorField(width: Int = 480, height: Int = 270): ImageBitmap {
    val grid = grid
    fun ease(fraction: Float) = fraction * fraction * (3 - 2 * fraction)
    fun channel(color: Int, shift: Int) = ((color shr shift) and 0xFF).toFloat()
    val pixels = IntArray(width * height)
    for (pixelY in 0 until height) {
        val gridY = pixelY * 4f / (height - 1)
        val row = gridY.toInt().coerceAtMost(3)
        val downFraction = ease(gridY - row)
        for (pixelX in 0 until width) {
            val gridX = pixelX * 4f / (width - 1)
            val col = gridX.toInt().coerceAtMost(3)
            val acrossFraction = ease(gridX - col)
            val topLeft = grid[row * 5 + col]
            val topRight = grid[row * 5 + col + 1]
            val bottomLeft = grid[(row + 1) * 5 + col]
            val bottomRight = grid[(row + 1) * 5 + col + 1]
            fun mix(shift: Int): Int {
                val top = channel(topLeft, shift) + (channel(topRight, shift) - channel(topLeft, shift)) * acrossFraction
                val bottom = channel(bottomLeft, shift) + (channel(bottomRight, shift) - channel(bottomLeft, shift)) * acrossFraction
                return (top + (bottom - top) * downFraction).toInt()
            }
            pixels[pixelY * width + pixelX] = (0xFF shl 24) or (mix(16) shl 16) or (mix(8) shl 8) or mix(0)
        }
    }
    return Bitmap.createBitmap(pixels, width, height, Bitmap.Config.ARGB_8888).asImageBitmap()
}

private fun ImageBitmap.scaledTo(size: IntSize): ImageBitmap {
    val bitmap = asAndroidBitmap().let { source -> if (source.config == Bitmap.Config.HARDWARE) source.copy(Bitmap.Config.ARGB_8888, false) else source }
    return Bitmap.createScaledBitmap(bitmap, size.width, size.height, true).asImageBitmap()
}

/**
 * Box blur: each pixel becomes the average of the pixels within [radius] of it, across then down.
 * Repeating it ([passes]) rounds the result off towards a Gaussian blur.
 */
private fun ImageBitmap.boxBlur(radius: Int, passes: Int): ImageBitmap {
    val bitmap = asAndroidBitmap()
    val width = bitmap.width
    val height = bitmap.height
    val pixels = IntArray(width * height).also { target -> bitmap.getPixels(target, 0, width, 0, 0, width, height) }
    val scratch = IntArray(width * height)
    repeat(passes) {
        blurLines(pixels, scratch, width, height, radius, horizontal = true)
        blurLines(scratch, pixels, width, height, radius, horizontal = false)
    }
    return Bitmap.createBitmap(pixels, width, height, Bitmap.Config.ARGB_8888).asImageBitmap()
}

/** One direction of the box blur, as a running sum: add the pixel entering the window, drop the one leaving. */
private fun blurLines(source: IntArray, target: IntArray, width: Int, height: Int, radius: Int, horizontal: Boolean) {
    val lines = if (horizontal) height else width
    val length = if (horizontal) width else height
    val windowSize = 2 * radius + 1
    for (line in 0 until lines) {
        fun indexOf(position: Int) = position.coerceIn(0, length - 1).let { along -> if (horizontal) line * width + along else along * width + line }
        var alpha = 0
        var red = 0
        var green = 0
        var blue = 0
        for (position in -radius..radius) {
            val pixel = source[indexOf(position)]
            alpha += pixel ushr 24
            red += (pixel shr 16) and 0xFF
            green += (pixel shr 8) and 0xFF
            blue += pixel and 0xFF
        }
        for (position in 0 until length) {
            target[indexOf(position)] = ((alpha / windowSize) shl 24) or ((red / windowSize) shl 16) or ((green / windowSize) shl 8) or (blue / windowSize)
            val leaving = source[indexOf(position - radius)]
            val entering = source[indexOf(position + radius + 1)]
            alpha += (entering ushr 24) - (leaving ushr 24)
            red += ((entering shr 16) and 0xFF) - ((leaving shr 16) and 0xFF)
            green += ((entering shr 8) and 0xFF) - ((leaving shr 8) and 0xFF)
            blue += (entering and 0xFF) - (leaving and 0xFF)
        }
    }
}
