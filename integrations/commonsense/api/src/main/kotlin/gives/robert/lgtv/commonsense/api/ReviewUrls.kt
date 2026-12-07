package gives.robert.lgtv.commonsense.api

/** Where Common Sense's reviews are. */
const val COMMON_SENSE_SITE = "https://www.commonsensemedia.org"

/**
 * The review page a title most likely has: its slug under movie-reviews or tv-reviews. A guess:
 * Common Sense may use the US title, or add "-0" for a second film of the same name.
 */
fun commonSenseReviewUrl(title: String, show: Boolean): String =
    "$COMMON_SENSE_SITE/${if (show) "tv-reviews" else "movie-reviews"}/${commonSenseSlug(title)}"

/** Common Sense's slug for a title: lower case, "&" as "and", anything else between words as one "-". */
fun commonSenseSlug(title: String): String = title.lowercase()
    .replace("&", "and")
    .replace("æ", "ae")
    .replace(Regex("[^a-z0-9]+"), "-")
    .trim('-')

/** Whether [url] looks like a Common Sense review page (worth reading). */
fun isCommonSenseReviewUrl(url: String): Boolean =
    Regex("""^https://www\.commonsensemedia\.org/(movie|tv)-reviews/[a-z0-9-]+/?$""").matches(url.trim())
