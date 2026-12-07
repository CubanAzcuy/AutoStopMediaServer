package gives.robert.lgtv.ui.glass

import androidx.compose.runtime.Immutable
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.sin
import kotlin.random.Random

/**
 * The generated picture of shapes and lines, in [palette]'s colours. Same seed, same layout: only
 * the colours change between palettes, so swapping palettes recolours the same picture.
 * [size] defaults to 1080p, the TV resolution it is shown at.
 */
fun geometricImage(seed: Int, palette: GeometricPalette = GeometricPalette.Purple, size: IntSize = IntSize(1920, 1080)): ImageBitmap {
    val bitmap = ImageBitmap(size.width, size.height)
    // Line weights are in dp; this density makes them match a 1080p TV at any image size.
    val density = Density(size.width / 1440f)
    CanvasDrawScope().draw(density, LayoutDirection.Ltr, Canvas(bitmap), Size(size.width.toFloat(), size.height.toFloat())) {
        GeometricScene.generate(Random(seed), palette).draw(this)
    }
    return bitmap
}

/*
 * How geometricImage draws: shapes and lines in code. Blurring and colour sampling are separate
 * (blurred() and sampleColors() in core/ui/glass), the same as for a poster image.
 *
 * Layers, back to front:
 *   1. gradient       the palette's base colours, at a random angle
 *   2. glows          a few large soft radial blobs
 *   3. lines          a band of thin parallel diagonals, plus a few long lines across
 *   4. shapes         rings, filled circles, polygons and rounded squares, faint
 *   5. constellation  dots joined to their nearest neighbours
 *
 * Everything is placed in fractions of the screen, so it fits any size. Same seed, same picture.
 */

/**
 * The colours of a generated picture.
 * - [base]: the gradient underneath, exactly 3 colours (so every palette draws the same layout).
 *   [shuffleBase] mixes their order per seed; off keeps them in order, e.g. grey → black.
 * - [shapes]: glows, lines and shapes pick from these evenly, so a colour's share is its count.
 * - [stars]: the constellation dots, the first three times out of four.
 */
@Immutable
data class GeometricPalette(
    val base: List<Color>,
    val shapes: List<Color>,
    val stars: Pair<Color, Color>,
    val shuffleBase: Boolean = true,
) {
    init {
        require(base.size == 3) { "base needs exactly 3 colours" }
    }

    companion object {
        /** Dark purples, mostly purple shapes with blue as an accent. The app's default, and Jellyfin's. */
        val Purple = GeometricPalette(
            base = listOf(Color(0xFF1A0B33), Color(0xFF250F4A), Color(0xFF140A3A)),
            shapes = listOf(
                Color(0xFF7B3FE4), Color(0xFF8E44F0), Color(0xFF9D5CFF), Color(0xFFB66DFF),
                Color(0xFF6A3BD8), Color(0xFF5B4BFF), Color(0xFF4A5BFF), Color(0xFF3A7BFF),
            ),
            stars = Color(0xFFC9A8FF) to Color(0xFFA9B8FF),
        )

        /** Grey to black, with Plex's yellows and oranges on top. */
        val Plex = GeometricPalette(
            base = listOf(Color(0xFF3A3A3F), Color(0xFF1E1E21), Color(0xFF080808)),
            shapes = listOf(
                Color(0xFFF6BE17), Color(0xFFE5A00D), Color(0xFFF0A51C), Color(0xFFF2C94C),
                Color(0xFFCC7A26), Color(0xFFD9822B), Color(0xFFE59A2F), Color(0xFFB8641E),
            ),
            stars = Color(0xFFFFD27A) to Color(0xFFF6BE17),
            shuffleBase = false,
        )
    }
}

private class Glow(val center: Offset, val radius: Float, val color: Color)

private class Shape(
    val kind: Int, // 0 ring, 1 filled circle, 2 polygon, 3 rounded square
    val center: Offset,
    val size: Float,
    val sides: Int,
    val rotation: Float,
    val color: Color,
    val filled: Boolean,
)

private class Line(val from: Offset, val to: Offset, val color: Color, val width: Float)

internal class GeometricScene private constructor(
    private val angle: Float,
    private val base: List<Color>,
    private val glows: List<Glow>,
    private val lines: List<Line>,
    private val shapes: List<Shape>,
    private val stars: List<Offset>,
    private val links: List<Pair<Int, Int>>,
    private val starColor: Color,
) {
    companion object {
        fun generate(random: Random, palette: GeometricPalette): GeometricScene {
            fun pick() = palette.shapes[random.nextInt(palette.shapes.size)]
            fun at() = Offset(random.nextFloat(), random.nextFloat())

            val glows = List(random.nextInt(3, 5)) {
                Glow(at(), 0.35f + random.nextFloat() * 0.35f, pick().copy(alpha = 0.28f + random.nextFloat() * 0.18f))
            }

            // A band of parallel diagonals somewhere on screen, then a few long lines across it.
            val lines = buildList {
                val bandAngle = (if (random.nextBoolean()) 1 else -1) * (25f + random.nextFloat() * 30f)
                val direction = Offset(cos(Math.toRadians(bandAngle.toDouble())).toFloat(), sin(Math.toRadians(bandAngle.toDouble())).toFloat())
                val normal = Offset(-direction.y, direction.x)
                val start = at()
                val color = pick()
                repeat(random.nextInt(8, 14)) { index ->
                    val middle = start + normal * (index * 0.018f)
                    val half = 0.12f + random.nextFloat() * 0.18f
                    add(Line(middle - direction * half, middle + direction * half, color.copy(alpha = 0.18f), 1.2f))
                }
                repeat(random.nextInt(3, 6)) {
                    add(Line(Offset(-0.1f, random.nextFloat()), Offset(1.1f, random.nextFloat()), pick().copy(alpha = 0.12f), 1f + random.nextFloat()))
                }
            }

            val shapes = List(random.nextInt(12, 20)) {
                val kind = random.nextInt(4)
                Shape(
                    kind = kind,
                    center = at(),
                    size = 0.03f + random.nextFloat() * random.nextFloat() * 0.16f, // mostly small, a few large
                    sides = random.nextInt(3, 7),
                    rotation = random.nextFloat() * 360f,
                    color = pick().copy(alpha = 0.10f + random.nextFloat() * 0.22f),
                    filled = kind == 1 || random.nextInt(3) == 0,
                )
            }

            // Constellation: dots, each joined to its nearest one or two neighbours.
            val stars = List(random.nextInt(14, 22)) { at() }
            val links = buildSet {
                stars.forEachIndexed { index, star ->
                    stars.indices.filter { other -> other != index }
                        .sortedBy { other -> (stars[other] - star).getDistanceSquared() }
                        .take(if (random.nextBoolean()) 1 else 2)
                        .filter { other -> (stars[other] - star).getDistance() < 0.22f }
                        .forEach { other -> add(minOf(index, other) to maxOf(index, other)) }
                }
            }.toList()

            return GeometricScene(
                angle = random.nextFloat() * 360f,
                // Shuffle even when it isn't used, so every palette uses the same random values (same layout).
                base = palette.base.shuffled(random).takeIf { palette.shuffleBase } ?: palette.base,
                glows = glows,
                lines = lines,
                shapes = shapes,
                stars = stars,
                links = links,
                starColor = if (random.nextInt(4) == 0) palette.stars.second else palette.stars.first,
            )
        }
    }

    fun draw(scope: DrawScope) = with(scope) {
        val width = size.width
        val height = size.height
        val unit = max(width, height)
        fun Offset.px() = Offset(x * width, y * height)

        // 1. Gradient across the screen at the scene's angle.
        val radians = Math.toRadians(angle.toDouble())
        val reach = hypot(width, height) / 2
        val halfSpan = Offset(cos(radians).toFloat(), sin(radians).toFloat()) * reach
        drawRect(Brush.linearGradient(base, start = center - halfSpan, end = center + halfSpan))

        // 2. Soft glows.
        glows.forEach { glow ->
            val glowCenter = glow.center.px()
            val radius = glow.radius * unit
            drawCircle(Brush.radialGradient(listOf(glow.color, Color.Transparent), center = glowCenter, radius = radius), radius, glowCenter)
        }

        // 3. Lines.
        lines.forEach { line -> drawLine(line.color, line.from.px(), line.to.px(), strokeWidth = line.width * density, cap = StrokeCap.Round) }

        // 4. Shapes.
        val stroke = Stroke(width = 1.5f * density)
        shapes.forEach { shape ->
            val shapeCenter = shape.center.px()
            val shapeSize = shape.size * unit
            val style = if (shape.filled) androidx.compose.ui.graphics.drawscope.Fill else stroke
            rotate(shape.rotation, pivot = shapeCenter) {
                when (shape.kind) {
                    0, 1 -> drawCircle(shape.color, shapeSize, shapeCenter, style = style)
                    2 -> drawPath(polygon(shapeCenter, shapeSize, shape.sides), shape.color, style = style)
                    else -> drawRoundRect(
                        shape.color,
                        topLeft = shapeCenter - Offset(shapeSize, shapeSize),
                        size = Size(shapeSize * 2, shapeSize * 2),
                        cornerRadius = CornerRadius(shapeSize * 0.25f),
                        style = style,
                    )
                }
            }
        }

        // 5. Constellation.
        links.forEach { (fromStar, toStar) ->
            drawLine(starColor.copy(alpha = 0.22f), stars[fromStar].px(), stars[toStar].px(), strokeWidth = 1f * density)
        }
        stars.forEach { star -> drawCircle(starColor.copy(alpha = 0.7f), 2.2f * density, star.px()) }
    }
}

/** Regular polygon with [sides] corners around [center], [radius] out. */
private fun polygon(center: Offset, radius: Float, sides: Int): Path = Path().apply {
    for (corner in 0 until sides) {
        val angle = 2 * Math.PI * corner / sides - Math.PI / 2
        val point = Offset(center.x + radius * cos(angle).toFloat(), center.y + radius * sin(angle).toFloat())
        if (corner == 0) moveTo(point.x, point.y) else lineTo(point.x, point.y)
    }
    close()
}
