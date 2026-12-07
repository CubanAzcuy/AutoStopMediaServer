package gives.robert.lgtv.ui.badge

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.tv.material3.Text
import gives.robert.lgtv.sdk.api.library.DynamicRange
import gives.robert.lgtv.sdk.api.library.Resolution
import gives.robert.lgtv.sdk.api.library.VideoTrack
import gives.robert.lgtv.ui.TvPreviewSurface

// Badges for a title's video and rating, drawn in code (no image files): sharp at any size, 4K
// screens included. Each takes a [height] and scales everything from it: frame, padding, text.

/** The dark plate inside a resolution badge's frame. */
private val Plate = Color(0xFF1F2526)

/** The grey strip under an HDR badge's rainbow. */
private val Caption = Color(0xFFD6D6D6)

/** The spectrum strip on an HDR badge, left to right. */
private val Rainbow = listOf(
    Color(0xFFD9418C), Color(0xFF4B3A8F), Color(0xFF2F5DA8), Color(0xFF49A6D9),
    Color(0xFF5FAE57), Color(0xFFF2E35A), Color(0xFFEE9B3E), Color(0xFFD9452F),
)

/**
 * The video's resolution as a framed badge: a metal frame around a dark plate, the label in the
 * same metal. 4K and 1080p are gold ("4K", "HD"), 720p silver ("HD"), SD white ("SD"). Nothing
 * for [Resolution.UNKNOWN].
 */
@Composable
fun ResolutionBadge(resolution: Resolution, modifier: Modifier = Modifier, height: Dp = 28.dp) {
    val (label, metal) = when (resolution) {
        Resolution.UHD_4K -> "4K" to Metal.Gold
        Resolution.FHD_1080P -> "HD" to Metal.Gold
        Resolution.HD_720P -> "HD" to Metal.Silver
        Resolution.SD -> "SD" to Metal.White
        Resolution.UNKNOWN -> return
    }
    val frame = height * 0.1f
    Box(
        modifier
            .height(height)
            .background(metal.brush, RoundedCornerShape(height * 0.06f))
            .padding(frame)
            .background(Plate),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            label,
            style = badgeText(sizeOf(height * 0.58f), FontWeight.ExtraBold, FontFamily.SansSerif)
                .copy(brush = metal.brush),
            modifier = Modifier.padding(horizontal = height * 0.32f),
        )
    }
}

/**
 * The age rating as a sticker: white, a black inner border, bold black serif letters ("PG-13",
 * "R", "TV-MA"). Shows whatever the server sends, so it works for any country's ratings.
 */
@Composable
fun AgeRatingBadge(rating: String, modifier: Modifier = Modifier, height: Dp = 28.dp) {
    val stroke = height * 0.06f
    Box(
        modifier
            .height(height)
            .background(Color.White, RoundedCornerShape(height * 0.12f))
            .padding(height * 0.1f)
            .border(stroke, Color.Black),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            rating,
            style = badgeText(sizeOf(height * 0.56f), FontWeight.Black, FontFamily.Serif, color = Color.Black),
            modifier = Modifier.padding(horizontal = height * 0.22f),
        )
    }
}

/**
 * The video's HDR format: the format big and white on black, a rainbow strip, and its name small
 * on grey below. HDR10 shows "HDR", HDR10+ "HDR10+", HLG "HLG", Dolby Vision "DV" and its profile
 * ("DV 8"). Nothing for SDR. [showCaption]: the name line; off by default below 32dp, where it would be
 * too small to read (then it's the format and the strip, the same height as the other badges).
 */
@Composable
fun DynamicRangeBadge(
    range: DynamicRange,
    modifier: Modifier = Modifier,
    dolbyVisionProfile: Int? = null,
    height: Dp = 28.dp,
    showCaption: Boolean = height >= 32.dp,
) {
    val (label, caption) = when (range) {
        DynamicRange.SDR -> return
        DynamicRange.HDR10 -> "HDR" to "High Dynamic Range"
        DynamicRange.HDR10_PLUS -> "HDR10+" to "High Dynamic Range"
        DynamicRange.HLG -> "HLG" to "Hybrid Log-Gamma"
        DynamicRange.DOLBY_VISION -> (dolbyVisionProfile?.let { "DV $it" } ?: "DV") to "Dolby Vision"
    }
    val edge = height * 0.05f
    Column(
        modifier
            .height(height)
            .width(IntrinsicSize.Max)
            .background(Color.White, RoundedCornerShape(height * 0.1f))
            .padding(edge),
    ) {
        Box(
            Modifier
                .weight(if (showCaption) 0.7f else 0.9f)
                .fillMaxWidth()
                .background(Color.Black),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                label,
                style = badgeText(sizeOf(height * if (showCaption) 0.48f else 0.6f), FontWeight.Bold, FontFamily.SansSerif, color = Color.White),
                modifier = Modifier.padding(horizontal = height * 0.18f),
            )
        }
        Box(
            Modifier
                .height(height * if (showCaption) 0.05f else 0.1f)
                .fillMaxWidth()
                .background(Brush.horizontalGradient(Rainbow)),
        )
        if (showCaption) Box(
            Modifier
                .weight(0.25f)
                .fillMaxWidth()
                .background(Caption),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                caption,
                style = badgeText(sizeOf(height * 0.13f), FontWeight.Normal, FontFamily.SansSerif, color = Color.Black)
                    .copy(letterSpacing = 0.18.em),
                modifier = Modifier.padding(horizontal = height * 0.12f),
            )
        }
    }
}

/**
 * A video's badges in a row: its resolution, then its HDR format (if any). E.g. on a details
 * screen: `VideoBadges(version.video)`.
 */
@Composable
fun VideoBadges(video: VideoTrack, modifier: Modifier = Modifier, height: Dp = 28.dp) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(height * 0.3f), verticalAlignment = Alignment.CenterVertically) {
        ResolutionBadge(video.resolution, height = height)
        DynamicRangeBadge(video.range, dolbyVisionProfile = video.dolbyVision?.profile, height = height)
    }
}

/** The metals for [ResolutionBadge]: a top-to-bottom sheen, used for both the frame and the label. */
private enum class Metal(colors: List<Color>) {
    Gold(listOf(Color(0xFFFBE58A), Color(0xFFEBC255), Color(0xFFD38D2E))),
    Silver(listOf(Color(0xFFF6F7F8), Color(0xFFC9CED3), Color(0xFF8F969D))),
    White(listOf(Color.White, Color(0xFFEDEDED), Color(0xFFD2D2D2))),
    ;

    val brush: Brush = Brush.verticalGradient(colors)
}

/** [size] as text size, ignoring the user's font scale: badges are artwork, sized by [height]. */
@Composable
private fun sizeOf(size: Dp): TextUnit = with(LocalDensity.current) { size.toPx().toSp() * fontScale }

/** Badge text: one tight line, centred on its box (no font padding above or below). */
private fun badgeText(size: TextUnit, weight: FontWeight, family: FontFamily, color: Color = Color.Unspecified) = TextStyle(
    fontSize = size,
    lineHeight = size,
    fontWeight = weight,
    fontFamily = family,
    color = color,
    platformStyle = PlatformTextStyle(includeFontPadding = false),
    lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.Both),
)

@Preview(name = "Media badges", widthDp = 640, heightDp = 360)
@Composable
internal fun MediaBadgesPreview() {
    TvPreviewSurface {
        Column(Modifier.padding(24.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Resolution.entries.forEach { ResolutionBadge(it, height = 36.dp) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                listOf("G", "PG", "PG-13", "R", "TV-MA").forEach { AgeRatingBadge(it, height = 36.dp) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                DynamicRangeBadge(DynamicRange.HDR10, height = 48.dp)
                DynamicRangeBadge(DynamicRange.HDR10_PLUS, height = 48.dp)
                DynamicRangeBadge(DynamicRange.HLG, height = 48.dp)
                DynamicRangeBadge(DynamicRange.DOLBY_VISION, dolbyVisionProfile = 8, height = 48.dp)
            }
        }
    }
}
