package gives.robert.lgtv.data.library.impl.rules

import gives.robert.lgtv.commonsense.api.suitableAge
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.storage.api.AgeFacts
import gives.robert.lgtv.storage.api.CatalogStore
import gives.robert.lgtv.storage.api.LibraryOwner

/**
 * Only titles suitable for [maxAge] and younger (null: no age limit, everything is kept). A
 * title's age is the first that says: an age set by hand, Common Sense's, its MPAA / TV rating's
 * (suitableAge); an episode takes what it lacks from its show. A title with no age at all is left
 * out. The server was already asked for titles up to the rating ceiling; this is the exact rule.
 *
 * The ages come from the owner's saved library ([catalog], as [owner]): ratings the server gave
 * when the owner last loaded Movies / Shows, and the Common Sense reviews linked to them.
 */
internal class AgeRule(
    private val catalog: CatalogStore,
    private val owner: LibraryOwner,
    private val maxAge: Int?,
) : TitleRule {

    override val limits: Boolean = maxAge != null

    override suspend fun keep(titles: List<MediaItem>): List<MediaItem> {
        val limit = maxAge ?: return titles
        val facts = catalog.ageFacts(owner)
        return titles.filter { title -> title.suitableFor(limit, facts) }
    }

    private fun MediaItem.suitableFor(limit: Int, facts: Map<String, AgeFacts>): Boolean {
        val own = facts[id]
        val show = seriesId?.let { showId -> facts[showId] }
        val age = suitableAge(
            officialRating = officialRating ?: own?.officialRating ?: show?.officialRating,
            commonSenseAge = own?.commonSenseAge ?: show?.commonSenseAge,
            ownAge = own?.ownAge ?: show?.ownAge,
        )
        return age != null && age <= limit
    }
}
