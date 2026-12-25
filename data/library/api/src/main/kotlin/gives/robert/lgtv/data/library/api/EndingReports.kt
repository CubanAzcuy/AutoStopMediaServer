package gives.robert.lgtv.data.library.api

import gives.robert.lgtv.sdk.api.library.MediaItem

/**
 * "This one ends wrong" from the player (a manually cut episode that stops early or runs on):
 * saved with who reported it, the title (an episode with its show's name), and where it was.
 */
interface EndingReports {
    /**
     * Reports [item]'s ending, seen at [positionMs], then runs [onSaved]. Saved in the session's
     * scope, not the screen's: asked, it finishes even if the screen goes.
     */
    fun report(item: MediaItem, positionMs: Long, onSaved: () -> Unit)
}
