package gives.robert.lgtv.data.library.api

import gives.robert.lgtv.sdk.api.library.MediaItem

/**
 * "This one ends wrong" from the player (a manually cut episode that stops early or runs on):
 * saved with who reported it, the title (an episode with its show's name), and where it was.
 */
interface EndingReports {
    /** Reports [item]'s ending, seen at [positionMs]. */
    suspend fun report(item: MediaItem, positionMs: Long)
}
