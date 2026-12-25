package gives.robert.lgtv.sdk.plex

import gives.robert.lgtv.sdk.api.library.MediaItem
import java.text.Collator

/** A to Z by sort title, ignoring case and accents: "Élite" and "eXistenZ" are among the Es. */
internal fun List<MediaItem>.sortedByTitle(): List<MediaItem> {
    val collator = Collator.getInstance().apply { strength = Collator.PRIMARY }
    return sortedWith(compareBy(collator) { item: MediaItem -> item.sortName })
}
