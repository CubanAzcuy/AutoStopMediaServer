package gives.robert.lgtv.feature.gallery.impl

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import gives.robert.lgtv.sdk.api.library.DynamicRange
import gives.robert.lgtv.sdk.api.library.Resolution
import gives.robert.lgtv.ui.badge.AgeRatingBadge
import gives.robert.lgtv.ui.badge.DynamicRangeBadge
import gives.robert.lgtv.ui.badge.MediaBadge
import gives.robert.lgtv.ui.badge.ResolutionBadge
import gives.robert.lgtv.ui.badge.VhsSpine

/** Every badge, at card size and large, to check they scale cleanly. */
@Composable
internal fun BadgesDemo() {
    Column(
        Modifier.fillMaxSize().padding(start = 96.dp, top = 160.dp, end = 96.dp),
        verticalArrangement = Arrangement.spacedBy(28.dp),
    ) {
        for (height in listOf(28.dp, 56.dp)) {
            Text("Height $height", style = MaterialTheme.typography.titleSmall)
            BadgeRow(height) { Resolution.entries.forEach { ResolutionBadge(it, height = height) } }
            BadgeRow(height) { listOf("G", "PG", "PG-13", "R", "NC-17", "TV-MA").forEach { AgeRatingBadge(it, height = height) } }
            BadgeRow(height) {
                // Taller than the others: it has a caption line under the format.
                val hdr = height * 1.4f
                DynamicRangeBadge(DynamicRange.HDR10, height = hdr)
                DynamicRangeBadge(DynamicRange.HDR10_PLUS, height = hdr)
                DynamicRangeBadge(DynamicRange.HLG, height = hdr)
                listOf(5, 7, 8).forEach { DynamicRangeBadge(DynamicRange.DOLBY_VISION, dolbyVisionProfile = it, height = hdr) }
            }
        }
    }
}

@Composable
private fun BadgeRow(height: Dp, content: @Composable () -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(height * 0.4f), verticalAlignment = Alignment.CenterVertically) { content() }
}

/** A shelf of tapes, all one size, title text only (the gallery has no server: no art or pictures). */
@Composable
internal fun VhsSpinesDemo() {
    val ratedR4k = listOf(MediaBadge.AgeRating("R"), MediaBadge.Quality(Resolution.UHD_4K), MediaBadge.Hdr(DynamicRange.DOLBY_VISION, 8))
    val ratedPg = listOf(MediaBadge.AgeRating("PG"), MediaBadge.Quality(Resolution.HD_720P))
    // Standing on one shelf line, like the photo.
    Row(
        Modifier.fillMaxSize().padding(start = 96.dp, bottom = 32.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.Bottom,
    ) {
        VhsSpine("I Come in Peace", badges = ratedR4k, color = Color(0xFF2BB3C9))
        VhsSpine("The Last Horror Movie", badges = ratedR4k, color = Color(0xFF221A1A))
        VhsSpine("Robocop", badges = ratedR4k, color = Color(0xFF1E3A8A))
        VhsSpine("Hellraiser: Inferno", badges = ratedR4k, color = Color(0xFF141414))
        VhsSpine("Ghost World", badges = ratedPg, color = Color(0xFF3FB27F))
        VhsSpine("Doug's 1st Movie", badges = ratedPg, color = Color(0xFFE8EEF2))
    }
}
