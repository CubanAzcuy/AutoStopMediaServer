package gives.robert.lgtv.sdk.api.library

/**
 * The age an MPAA or US TV rating stands for: the age from which it's meant to be fine without
 * a parent. Null for ratings that don't say (NR, Unrated, other countries' ratings).
 */
fun officialRatingAge(officialRating: String?): Int? = when (officialRating?.trim()?.uppercase()?.removePrefix("US-")) {
    "TV-Y" -> 4
    "G", "TV-G", "E" -> 5
    "TV-Y7", "TV-Y7-FV" -> 7
    "PG", "TV-PG", "E10+" -> 10
    "PG-13", "T" -> 13
    "TV-14" -> 14
    "R", "TV-MA", "M" -> 17
    "NC-17", "AO" -> 18
    else -> null
}

/**
 * What a server is asked to stay within for an age limit: the US ratings up to one step above
 * [maxAge]. One step above because Common Sense (or your own age for a title) can call it younger
 * than its rating (a PG-13 it says is fine at 10); the app then filters exactly. Titles with no US rating aren't excluded
 * (Common Sense, or a review linked by hand, may still allow them).
 */
class RatingCeiling private constructor(
    /** The age of the highest rating allowed. */
    val age: Int,
) {
    companion object {
        /** Every US film and TV rating with its age, youngest first. */
        private val RATINGS = listOf(
            "TV-Y" to 4,
            "G" to 5, "TV-G" to 5,
            "TV-Y7" to 7, "TV-Y7-FV" to 7,
            "PG" to 10, "TV-PG" to 10,
            "PG-13" to 13,
            "TV-14" to 14,
            "R" to 17, "TV-MA" to 17,
            "NC-17" to 18,
        )

        /** The ages the ratings step through. */
        private val STEPS = RATINGS.map { (_, age) -> age }.distinct()

        /** The highest rating at each step (what Jellyfin's maximum rating is given). */
        private val HIGHEST = mapOf(4 to "TV-Y", 5 to "TV-G", 7 to "TV-Y7", 10 to "PG", 13 to "PG-13", 14 to "TV-14", 17 to "R", 18 to "NC-17")

        /** The ceiling for [maxAge]; null when it lets every rating through (17 and over). */
        fun forAge(maxAge: Int): RatingCeiling? {
            val step = STEPS.firstOrNull { age -> age > maxAge } ?: return null
            return if (step >= STEPS.last()) null else RatingCeiling(step)
        }
    }

    /** The highest rating allowed (for a server that takes a maximum: Jellyfin). */
    val highest: String = HIGHEST.getValue(age)

    /** The ratings above the ceiling (for a server that excludes a list: Plex). */
    val excluded: List<String> = RATINGS.filter { (_, ratingAge) -> ratingAge > age }.map { (rating, _) -> rating }

    override fun equals(other: Any?): Boolean = other is RatingCeiling && other.age == age
    override fun hashCode(): Int = age
    override fun toString(): String = "RatingCeiling($highest)"
}
