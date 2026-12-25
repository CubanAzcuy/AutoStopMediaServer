package gives.robert.lgtv.feature.search.impl

import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.data.library.api.WatchSession
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.ui.shelf.lengthLeft

/** Why [item] can't start in the time left, for both searches; null when it can (always, untimed). */
internal fun WatchClock.refusalOf(item: MediaItem): String? {
    if (session.value == WatchSession.Unlimited) return null
    val length = item.lengthLeft() ?: return "Length unknown: can't play on a timed account"
    return if (fits(length)) null else "Not enough time left for this one"
}
