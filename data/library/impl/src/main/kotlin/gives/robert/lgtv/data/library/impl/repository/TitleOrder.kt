package gives.robert.lgtv.data.library.impl.repository

import gives.robert.lgtv.sdk.api.library.MediaItem
import java.text.Collator

/**
 * This A–Z list (by sort title, as the server sent it) with [added] put in their places; the
 * list's own order is left as it is.
 */
internal fun List<MediaItem>.withInTitleOrder(added: List<MediaItem>): List<MediaItem> {
    if (added.isEmpty()) return this
    val collator = Collator.getInstance().apply { strength = Collator.PRIMARY }
    val merged = toMutableList()
    added.forEach { title ->
        val after = merged.indexOfFirst { listed -> collator.compare(listed.sortName, title.sortName) > 0 }
        merged.add(if (after < 0) merged.size else after, title)
    }
    return merged
}
