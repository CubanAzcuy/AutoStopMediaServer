package gives.robert.lgtv.ui.badge

import android.content.Context
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.PathOperation
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import gives.robert.lgtv.ui.RemoteImage
import gives.robert.lgtv.ui.TvPreviewSurface
import gives.robert.lgtv.ui.rememberRemoteBitmap
import kotlin.math.roundToInt

/** The rental case: a white printed label, when the server gives no colour up front (see [VhsSpine]). */
private val RentalPaper = Color(0xFFF3F2EE)
private val RentalInk = Color(0xFF111111)

private val CassetteBlack = Color(0xFF151515)

private val CassetteSlot = Color(0xFF2A2A2A)

private val CassetteLip = Color(0xFF0B0B0B)


/**
 * A VHS tape seen from its spine, the way tapes stand on a shelf: a spine in the movie's colours
 * with its title art running down it, a picture window, its badges (rating, resolution, HDR) at
 * the foot, and the black plastic of the cassette below. Every spine at the same [width] is the
 * same size (about 5.6× as tall), so a shelf of them lines up.
 *
 * - [logoUrl]: the title art (`MediaItem.artwork.logo`), turned on its side. Until it's loaded,
 *   or without it, [title] is written down the spine in the display font.
 * - [pictureUrl]: the window's picture; the poster works best (`artwork.poster`), cropped square.
 * - [color]: the spine's colour, known up front (e.g. `artwork.posterColor`). Null: a rental
 *   case instead of waiting on the picture: a white label with the title and [category] printed
 *   down it and a barcode. Text turns black on light colours.
 * - [category]: the rental label's second line ("Drama/Crime"); only on a rental case.
 * - [badges]: from the presenter (`badgesOf(item)`), stacked at the foot.
 * - [context]: for loading the pictures; in a lazy row, read it once in the row and pass it.
 */
@Composable
fun VhsSpine(
    title: String,
    modifier: Modifier = Modifier,
    logoUrl: String? = null,
    pictureUrl: String? = null,
    badges: List<MediaBadge> = emptyList(),
    color: Color? = null,
    category: String? = null,
    width: Dp = 40.dp,
    context: Context = LocalContext.current.applicationContext,
) {
    val rental = color == null
    val spine = color ?: RentalPaper
    val ink = if (spine.luminance() > 0.5f) Color.Black else Color.White
    val pad = width * 0.1f
    val density = LocalDensity.current
    Column(
        modifier
            .width(width)
            .aspectRatio(1f / 5.6f)
            .clip(RoundedCornerShape(width * 0.04f))
            .background(spine)
            // A little shading: lighter at the top, scuffed darker at the bottom, like card stock.
            .background(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.08f), Color.Transparent, Color.Black.copy(alpha = 0.22f))))
            .border(1.dp, Color.Black.copy(alpha = 0.25f), RoundedCornerShape(width * 0.04f)),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        // The picture window, near the top like a label.
        if (pictureUrl != null) {
            RemoteImage(
                pictureUrl,
                contentDescription = null,
                modifier = Modifier
                    .padding(start = pad, end = pad, top = pad)
                    .fillMaxWidth()
                    .aspectRatio(1f)
                    .border(1.dp, ink.copy(alpha = 0.6f)),
            )
        }
        // A rental case: the title printed down the label, with its category and a barcode.
        if (rental) {
            RentalLabel(title, category, width, Modifier.weight(1f).fillMaxWidth().padding(vertical = pad))
            Barcode(title, Modifier.fillMaxWidth().height(width * 0.9f).padding(horizontal = width * 0.18f))
        } else Box(
            Modifier
                .weight(1f)
                .fillMaxWidth()
                .padding(vertical = pad, horizontal = width * 0.08f),
            contentAlignment = Alignment.Center,
        ) {
            // The title art is loaded once per URL and drawn as a plain image: a Glide image here
            // (turned on its side) restarted its request whenever the screen recomposed, e.g. each
            // focus move, and blanked for a frame. Text until it's loaded, or if there is none.
            val logo = rememberRemoteBitmap(logoUrl, maxWidth = 320, maxHeight = 120, context = context)
            if (logo != null) {
                Image(
                    logo,
                    contentDescription = title,
                    contentScale = ContentScale.Fit,
                    modifier = Modifier.sideways().fillMaxSize(),
                )
            } else {
                // The name while the title art loads (or if it has none, or it failed).
                Text(
                    title.uppercase(),
                    color = ink,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    style = MaterialTheme.typography.displaySmall.copy(
                        fontSize = with(density) { (width * if (title.length > 14) 0.42f else 0.56f).toSp() },
                        letterSpacing = 0.04.em,
                    ),
                    modifier = Modifier.sideways(),
                )
            }
        }
        // The foot: the title's badges, stacked (in place of the printed VHS logos).
        Column(
            Modifier.fillMaxWidth().padding(pad),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(width * 0.06f),
        ) {
            badges.forEach { badge ->
                // 40% of the spine's width (16dp on a 40dp spine), for reading from the couch. A wide
                // one ("TV-MA", "DV 7") shrinks to fit across the spine rather than being cut off.
                val height = width * 0.4f
                val fit = Modifier.shrinkToFitWidth()
                when (badge) {
                    is MediaBadge.AgeRating -> AgeRatingBadge(badge.rating, fit, height = height)
                    is MediaBadge.Quality -> ResolutionBadge(badge.resolution, fit, height = height)
                    is MediaBadge.Hdr -> DynamicRangeBadge(badge.range, fit, dolbyVisionProfile = badge.dolbyVisionProfile, height = height)
                }
            }
        }
        CassetteFoot(width)
    }
}

/**
 * The "VHS" mark from a tape's spine: the letters in the spine's ink, or in a box ([boxed]), like
 * the logo printed at the bottom of most spines.
 */
@Composable
fun VhsMark(ink: Color = Color.White, height: Dp = 16.dp, boxed: Boolean = false) {
    val size = with(androidx.compose.ui.platform.LocalDensity.current) { (height * 0.72f).toSp() }
    Box(
        Modifier
            .height(height)
            .then(if (boxed) Modifier.border(height * 0.08f, ink).padding(horizontal = height * 0.25f) else Modifier),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            "VHS",
            color = ink,
            style = MaterialTheme.typography.labelSmall.copy(
                fontSize = size,
                lineHeight = size,
                fontWeight = FontWeight.Black,
                fontFamily = FontFamily.SansSerif,
                letterSpacing = 0.02.em,
            ),
        )
    }
}

/**
 * The black plastic of the cassette below the box, with the notch the reels' door leaves. Drawn
 * on a Spacer with drawWithCache: the shapes are worked out once per size, no Canvas node.
 */
@Composable
private fun CassetteFoot(width: Dp) {
    Spacer(
        Modifier
            .fillMaxWidth()
            .height(width * 0.2f)
            .drawWithCache {
                // The notch: a lighter slot in the middle, and a darker lip along the top.
                val slot = Size(size.width * 0.34f, size.height * 0.5f)
                val slotAt = Offset((size.width - slot.width) / 2f, size.height - slot.height)
                val lip = Size(size.width, size.height * 0.12f)
                onDrawBehind {
                    drawRect(CassetteBlack)
                    drawRect(CassetteSlot, topLeft = slotAt, size = slot)
                    drawRect(CassetteLip, size = lip)
                }
            },
    )
}

/**
 * Measures its content at its natural width; if that's wider than there's room for, draws it
 * scaled down (keeping its shape) to fit. One layout pass, no recomposition.
 */
private fun Modifier.shrinkToFitWidth(): Modifier = layout { measurable, constraints ->
    val placeable = measurable.measure(constraints.copy(minWidth = 0, maxWidth = Constraints.Infinity))
    val scale = if (constraints.hasBoundedWidth && placeable.width > constraints.maxWidth) {
        constraints.maxWidth.toFloat() / placeable.width
    } else {
        1f
    }
    val width = (placeable.width * scale).roundToInt()
    val height = (placeable.height * scale).roundToInt()
    layout(width, height) {
        placeable.placeWithLayer((width - placeable.width) / 2, (height - placeable.height) / 2) {
            scaleX = scale
            scaleY = scale
        }
    }
}

/**
 * Lays its content out on its side: measured as if the box were turned 90°, then drawn turned,
 * so text and pictures run down the spine (reading top to bottom).
 */
private fun Modifier.sideways(): Modifier = this
    .layout { measurable, constraints ->
        val placeable = measurable.measure(
            constraints.copy(
                minWidth = constraints.minHeight, maxWidth = constraints.maxHeight,
                minHeight = constraints.minWidth, maxHeight = constraints.maxWidth,
            ),
        )
        layout(placeable.height, placeable.width) {
            placeable.place((placeable.height - placeable.width) / 2, (placeable.width - placeable.height) / 2)
        }
    }
    .rotate(90f)

@Preview(name = "VHS spines", widthDp = 640, heightDp = 420)
@Composable
internal fun VhsSpinePreview() {
    TvPreviewSurface {
        androidx.compose.foundation.layout.Row(Modifier.padding(24.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            val badges = listOf(MediaBadge.AgeRating("R"), MediaBadge.Quality(gives.robert.lgtv.sdk.api.library.Resolution.UHD_4K))
            VhsSpine("Robocop", badges = badges, color = Color(0xFF1E3A8A))
            VhsSpine("Ghost World", badges = badges, color = Color(0xFF3FB27F))
            VhsSpine("Hellraiser: Inferno", badges = badges, color = Color(0xFF151515))
            VhsSpine("Batman", badges = badges, category = "Action/Crime")
        }
    }
}

/**
 * The rental case's printed label, down the spine: the title in bold, and under it [category]
 * small. Plain black sans on white, like a store's printed sticker.
 */
@Composable
private fun RentalLabel(title: String, category: String?, width: Dp, modifier: Modifier) {
    val density = LocalDensity.current
    val titleSize = with(density) { (width * if (title.length > 16) 0.34f else 0.42f).toSp() }
    val lineSize = with(density) { (width * 0.22f).toSp() }
    Box(modifier, contentAlignment = Alignment.Center) {
        Column(Modifier.sideways(), horizontalAlignment = Alignment.Start) {
            Text(
                title,
                color = RentalInk,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = TextStyle(fontFamily = FontFamily.SansSerif, fontWeight = FontWeight.Bold, fontSize = titleSize, lineHeight = titleSize),
            )
            if (category != null) {
                Text(
                    category.uppercase(),
                    color = RentalInk.copy(alpha = 0.75f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    style = TextStyle(fontFamily = FontFamily.SansSerif, fontSize = lineSize, lineHeight = lineSize, letterSpacing = 0.04.em),
                )
            }
        }
    }
}

/**
 * A barcode across the label: bars of varying thickness, the same for the same [seed] every
 * time (from the title), drawn with drawWithCache on a Spacer.
 */
@Composable
private fun Barcode(seed: String, modifier: Modifier) {
    Spacer(
        modifier.drawWithCache {
            val random = java.util.Random(seed.hashCode().toLong())
            val height = size.height
            val unit = height / 60f
            val bars = buildList {
                var barY = 0f
                while (barY < height) {
                    val bar = unit * (1 + random.nextInt(3))
                    if (random.nextBoolean()) add(barY to bar)
                    barY += bar + unit
                }
            }
            onDrawBehind {
                bars.forEach { (barTop, barHeight) -> drawRect(RentalInk, topLeft = Offset(0f, barTop), size = Size(size.width, barHeight)) }
            }
        },
    )
}

