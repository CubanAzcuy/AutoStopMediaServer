package gives.robert.lgtv.feature.player.impl

import android.util.Log
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.api.Picks
import gives.robert.lgtv.data.library.api.picksFor
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import kotlinx.coroutines.async
import kotlinx.coroutines.cancel
import kotlinx.coroutines.coroutineScope

/** What the player opens with: the title, the [picks] it plays with, and the ways the server can stream them (or why none). */
data class Playback(val item: MediaItem, val picks: Picks, val streams: ApiResult<List<PlaybackStream>>)

/** The episodes around the one playing; null: there isn't one (or it's not an episode). */
data class Neighbours(val previous: MediaItem? = null, val next: MediaItem? = null)

/** Loads what the player plays. */
@Inject
class LoadPlayback(private val library: LibraryRepository) {

    companion object {
        private const val TAG = "LoadPlayback"
    }

    /**
     * The item (for its title and tracks) and where to stream it from, together. Opened without
     * picks (from Home, the next episode…), the account's last ones for the title are used, once
     * its tracks are known.
     */
    suspend operator fun invoke(key: Player): ApiResult<Playback> = coroutineScope {
        val saved = if (key.versionId == null) library.choice(key.itemId) else null
        val asked = Picks(key.versionId, key.audioId, key.subtitleId)
        val details = async { library.details(key.itemId) }
        val early = if (saved == null) async { streams(key.itemId, asked) } else null
        when (val result = details.await()) {
            is ApiResult.Error -> {
                early?.cancel()
                ApiResult.Error(result.type)
            }
            is ApiResult.Content -> {
                val picks = saved?.picksFor(result.value.versions) ?: asked
                ApiResult.Content(Playback(result.value, picks, early?.await() ?: streams(key.itemId, picks)))
            }
        }
    }

    /** The ways to play [itemId] with [picks], best first. */
    suspend fun streams(itemId: String, picks: Picks): ApiResult<List<PlaybackStream>> {
        val result = library.possibleStreams(itemId, picks.versionId, picks.audioId, picks.subtitleId)
        when (result) {
            // The kind of error only: its message can name the server and the request.
            is ApiResult.Error -> Log.w(TAG, "no streams: ${result.type::class.simpleName}")
            // What the server offered (no URLs: they're long and say where the server is).
            is ApiResult.Content -> Log.i(TAG, "streams: " + result.value.joinToString { "${it.method} ${it.format} ${it.container}" })
        }
        return result
    }

    /** The episodes before and after [item], so previous / next chapter can go to them. */
    suspend fun neighbours(item: MediaItem): Neighbours = coroutineScope {
        if (item.type != ItemType.EPISODE) return@coroutineScope Neighbours()
        val next = async { library.nextEpisode(item.id).orNull("next episode") }
        val previous = library.previousEpisode(item.id).orNull("previous episode")
        Neighbours(previous = previous, next = next.await())
    }

    private fun <T> ApiResult<T>.orNull(what: String): T? = when (this) {
        is ApiResult.Content -> value
        is ApiResult.Error -> {
            Log.w(TAG, "$what failed: ${type::class.simpleName}")
            null
        }
    }
}
