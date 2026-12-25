package gives.robert.lgtv.data.library.impl.rules

import gives.robert.lgtv.commonsense.api.suitableAge
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.RatingCeiling
import gives.robert.lgtv.sdk.api.library.officialRatingAge
import gives.robert.lgtv.storage.api.AgeFacts
import gives.robert.lgtv.storage.api.CatalogItem

/**
 * Only titles suitable for [maxAge] and younger (null: no age limit, everything is kept).
 *
 * An age the owner set by hand (on the title, or for an episode on its show) alone decides: within
 * the limit it's shown, whatever its official rating; above the limit it's hidden. Without one, a
 * title rated above the server's rating ceiling ([RatingCeiling], one rating step above the limit)
 * is left out, whatever Common Sense says; within the ceiling its age is Common Sense's, else its
 * MPAA / TV rating's (suitableAge); an episode takes what it lacks from its show. A title with no
 * age at all is left out.
 *
 * Lists are limited to the ceiling by the server, so the titles allowed by hand above it
 * ([allowedAboveCeiling]) have to be asked for one by one.
 *
 * The ages come from the owner's saved library ([saved]): ratings the server gave when the owner
 * last loaded Movies / Shows, and the Common Sense reviews linked to them.
 */
internal class AgeRule(
    private val saved: SavedCatalog,
    private val maxAge: Int?,
) : TitleRule {

    override val limits: Boolean = maxAge != null

    override suspend fun keep(titles: List<MediaItem>): List<MediaItem> {
        val limit = maxAge ?: return titles
        val facts = saved.ageFacts()
        return titles.filter { title -> title.suitableFor(limit, facts) }
    }

    /**
     * The saved movies and shows an age set by hand allows although they're rated above the server's
     * ceiling (usually none): the server's lists don't have them.
     */
    suspend fun allowedAboveCeiling(): List<CatalogItem> {
        val limit = maxAge ?: return emptyList()
        val ceiling = RatingCeiling.forAge(limit) ?: return emptyList()
        return saved.setByHand()
            .filter { rating ->
                val ownAge = rating.ownAge
                val ratingAge = officialRatingAge(rating.item.officialRating)
                ownAge != null && ownAge <= limit && ratingAge != null && ratingAge > ceiling.age
            }
            .map { rating -> rating.item }
    }

    private fun MediaItem.suitableFor(limit: Int, facts: Map<String, AgeFacts>): Boolean {
        val own = facts[id]
        val show = seriesId?.let { showId -> facts[showId] }
        val ownAge = own?.ownAge ?: show?.ownAge
        if (ownAge != null) return ownAge <= limit
        val rating = officialRating ?: own?.officialRating ?: show?.officialRating
        val ceiling = RatingCeiling.forAge(limit)
        val ratingAge = officialRatingAge(rating)
        if (ceiling != null && ratingAge != null && ratingAge > ceiling.age) return false
        val age = suitableAge(
            officialRating = rating,
            commonSenseAge = own?.commonSenseAge ?: show?.commonSenseAge,
        )
        return age != null && age <= limit
    }
}
