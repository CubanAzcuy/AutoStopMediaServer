package gives.robert.lgtv.data.library.impl.watching

import gives.robert.lgtv.sdk.api.library.LibraryApi
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.PlaybackReport

/** The owner's watching: the server keeps it, so titles come as the server sent them. */
internal class ServerWatching(private val server: LibraryApi) : Watching {
    override suspend fun adjust(titles: List<MediaItem>): List<MediaItem> = titles
    override suspend fun continueWatching(): List<String>? = null
    override suspend fun setPlayed(itemId: String, played: Boolean) = server.setPlayed(itemId, played)
    override suspend fun report(report: PlaybackReport) = server.reportPlayback(report)
}
