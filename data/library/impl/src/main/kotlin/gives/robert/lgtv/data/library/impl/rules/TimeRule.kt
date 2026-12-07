package gives.robert.lgtv.data.library.impl.rules

import gives.robert.lgtv.data.library.api.WatchClock
import gives.robert.lgtv.data.library.api.WatchSession
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.storage.api.CatalogStore
import gives.robert.lgtv.storage.api.LibraryOwner
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds

/**
 * Only titles that fit in the time left ([clock]; an untimed account keeps everything). A title's
 * length is what the server sent, else what's saved ([catalog], the owner's library); what's left
 * of one part-way through is what counts, so this runs after the account's own resume points are
 * in. One with no known length is left out (it might not fit). Shows stay (their overview offers
 * the next episode, if it fits).
 */
internal class TimeRule(
    private val clock: WatchClock,
    private val catalog: CatalogStore,
    private val owner: LibraryOwner,
) : TitleRule {

    override val limits: Boolean get() = clock.session.value != WatchSession.Unlimited

    override suspend fun keep(titles: List<MediaItem>): List<MediaItem> {
        if (!limits) return titles
        val lengths = catalog.runtimes(owner)
        return titles.filter { title -> title.fits(lengths) }
    }

    private fun MediaItem.fits(lengths: Map<String, Long>): Boolean {
        if (type == ItemType.SERIES) return true
        val length = runtime ?: lengths[id]?.milliseconds ?: return false
        val left = (length - (userData.resumePosition ?: Duration.ZERO)).coerceAtLeast(Duration.ZERO)
        return clock.fits(left)
    }
}
