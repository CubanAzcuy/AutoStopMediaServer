package gives.robert.lgtv.ui.badge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import gives.robert.lgtv.sdk.api.library.DynamicRange
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.Resolution
import gives.robert.lgtv.sdk.api.library.bestVideo
import gives.robert.lgtv.ui.format.hoursAndMinutes

/**
 * One fact about a title, to show as a badge: its age rating, its resolution, or its HDR format.
 * Plain data, so a presenter can make the list ([badgesOf]) and the screen just draws it
 * ([MediaBadgeRow]).
 */
@Immutable
sealed interface MediaBadge {
    data class AgeRating(val rating: String) : MediaBadge
    data class Quality(val resolution: Resolution) : MediaBadge
    data class Hdr(val range: DynamicRange, val dolbyVisionProfile: Int? = null) : MediaBadge
}

/** The badges for [item]: rating, then its best video's resolution and HDR format (if any). */
fun badgesOf(item: MediaItem): List<MediaBadge> {
    val video = item.bestVideo
    return listOfNotNull(
        item.officialRating?.let { MediaBadge.AgeRating(it) },
        video?.resolution?.takeIf { it != Resolution.UNKNOWN }?.let { MediaBadge.Quality(it) },
        video?.takeIf { it.isHdr }?.let { MediaBadge.Hdr(it.range, it.dolbyVision?.profile) },
    )
}

/**
 * The same facts as one line of text: "1992 · R · 2h 10m · 4K · Dolby Vision 7 · Western".
 * Year, rating, runtime, resolution, HDR format, up to two genres; anything missing is left out.
 */
fun factsLineOf(item: MediaItem): String {
    val video = item.bestVideo
    return listOfNotNull(
        item.year?.toString(),
        item.officialRating,
        item.runtime?.hoursAndMinutes(),
        video?.resolution?.label(),
        video?.takeIf { it.isHdr }?.let { hdrLabel(it.range, it.dolbyVision?.profile) },
        item.genres.take(2).joinToString(", ").takeIf { it.isNotEmpty() },
    ).joinToString(" · ")
}

/** The part of [factsLineOf] the badges don't show: year · runtime · genres. To sit beside them. */
fun factsBesideBadgesOf(item: MediaItem): String = listOfNotNull(
    item.year?.toString(),
    item.runtime?.hoursAndMinutes(),
    item.genres.take(2).joinToString(", ").takeIf { it.isNotEmpty() },
).joinToString(" · ")

private fun Resolution.label(): String? = when (this) {
    Resolution.UHD_4K -> "4K"
    Resolution.FHD_1080P -> "1080p"
    Resolution.HD_720P -> "720p"
    Resolution.SD -> "SD"
    Resolution.UNKNOWN -> null
}

private fun hdrLabel(range: DynamicRange, profile: Int?): String? = when (range) {
    DynamicRange.SDR -> null
    DynamicRange.HDR10 -> "HDR10"
    DynamicRange.HDR10_PLUS -> "HDR10+"
    DynamicRange.HLG -> "HLG"
    DynamicRange.DOLBY_VISION -> if (profile != null) "Dolby Vision $profile" else "Dolby Vision"
}

/** [badges] in a row, each drawn by its badge composable, all [height] tall. */
@Composable
fun MediaBadgeRow(badges: List<MediaBadge>, modifier: Modifier = Modifier, height: Dp = 18.dp) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(height * 0.3f), verticalAlignment = Alignment.CenterVertically) {
        badges.forEach { badge ->
            when (badge) {
                is MediaBadge.AgeRating -> AgeRatingBadge(badge.rating, height = height)
                is MediaBadge.Quality -> ResolutionBadge(badge.resolution, height = height)
                is MediaBadge.Hdr -> DynamicRangeBadge(badge.range, dolbyVisionProfile = badge.dolbyVisionProfile, height = height)
            }
        }
    }
}
