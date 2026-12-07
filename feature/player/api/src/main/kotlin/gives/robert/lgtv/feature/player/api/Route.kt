package gives.robert.lgtv.feature.player.api

import androidx.navigation3.runtime.NavKey
import kotlinx.serialization.Serializable

/**
 * The video player, full screen: [itemId] (MediaItem.id) in the picked version, audio and
 * subtitles (the ids from MediaVersion / its tracks; null subtitles = off), from [startMs].
 * [fromDetails]: opened from the title's page (details or overview), so when it ends, going back
 * is going to that page; otherwise the player puts the title's page in its place.
 */
@Serializable
data class Player(
    val itemId: String,
    val versionId: String?,
    val audioId: String?,
    val subtitleId: String?,
    val startMs: Long = 0,
    val fromDetails: Boolean = false,
) : NavKey
