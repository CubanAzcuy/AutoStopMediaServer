package gives.robert.lgtv.feature.gallery.impl

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Shader
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import kotlin.random.Random

/**
 * Made-up posters for the demos, in place of bundled pictures: a gradient between two random
 * colours with a few soft circles over it. The same [seed] always makes the same poster.
 */
internal object ColorPosters {
    private const val WIDTH = 480
    private const val HEIGHT = 720
    private const val CIRCLES = 5

    fun make(seed: Int): ImageBitmap {
        val random = Random(seed)
        val bitmap = Bitmap.createBitmap(WIDTH, HEIGHT, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        paint.shader = LinearGradient(0f, 0f, WIDTH.toFloat(), HEIGHT.toFloat(), randomColor(random), randomColor(random), Shader.TileMode.CLAMP)
        canvas.drawRect(0f, 0f, WIDTH.toFloat(), HEIGHT.toFloat(), paint)
        paint.shader = null
        repeat(CIRCLES) {
            paint.color = randomColor(random) and 0x00FFFFFF or (0x60 shl 24)
            canvas.drawCircle(random.nextFloat() * WIDTH, random.nextFloat() * HEIGHT, WIDTH * (0.15f + random.nextFloat() * 0.35f), paint)
        }
        return bitmap.asImageBitmap()
    }

    /** A bright, fully opaque colour. */
    private fun randomColor(random: Random): Int {
        val hsv = floatArrayOf(random.nextFloat() * 360f, 0.55f + random.nextFloat() * 0.4f, 0.55f + random.nextFloat() * 0.4f)
        return android.graphics.Color.HSVToColor(hsv)
    }
}
