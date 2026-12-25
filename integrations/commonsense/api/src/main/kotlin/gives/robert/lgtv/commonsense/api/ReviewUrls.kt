package gives.robert.lgtv.commonsense.api

import java.text.Normalizer

/** Where Common Sense's reviews are. */
const val COMMON_SENSE_SITE = "https://www.commonsensemedia.org"

/** The site's address without its "www.", as people type it. */
private const val BARE_HOST = "commonsensemedia.org"

/** Accent marks, once split off their letters (é → e). */
private val ACCENT_MARKS = Regex("\\p{Mn}+")

/** Apostrophes, which a slug drops ("Ocean's" → "oceans"). */
private val APOSTROPHES = Regex("['’‘ʼ]")

private val NOT_SLUG = Regex("[^a-z0-9]+")

private val SCHEME = Regex("^([A-Za-z][A-Za-z0-9+.-]*)://")

private val REVIEW_PAGE = Regex("""^https://www\.commonsensemedia\.org/(movie|tv)-reviews/[a-z0-9-]+$""")

/**
 * The review page a title most likely has: its slug under movie-reviews or tv-reviews. A guess:
 * Common Sense may use the US title, or add "-0" for a second film of the same name.
 */
fun commonSenseReviewUrl(title: String, show: Boolean): String =
    "$COMMON_SENSE_SITE/${if (show) "tv-reviews" else "movie-reviews"}/${commonSenseSlug(title)}"

/**
 * Common Sense's slug for a title: lower case, no accents or apostrophes, "&" as "and", anything
 * else between words as one "-".
 */
fun commonSenseSlug(title: String): String = Normalizer.normalize(title, Normalizer.Form.NFD)
    .replace(ACCENT_MARKS, "")
    .lowercase()
    .replace(APOSTROPHES, "")
    .replace("&", "and")
    .replace("æ", "ae")
    .replace(NOT_SLUG, "-")
    .trim('-')

/**
 * The review page address [typed] means: "https://" and "www." added when left out, the query and a
 * last "/" dropped. Null when it isn't a Common Sense review page.
 */
fun normalizedReviewUrl(typed: String): String? {
    val trimmed = typed.trim()
    val scheme = SCHEME.find(trimmed)
    val schemeName = scheme?.groupValues?.get(1)?.lowercase()
    if (schemeName != null && schemeName != "https" && schemeName != "http") return null
    val address = trimmed.substring(scheme?.value?.length ?: 0).substringBefore('?').substringBefore('#')
    val typedHost = address.substringBefore('/')
    val host = typedHost.lowercase().let { name -> if (name == BARE_HOST) "www.$BARE_HOST" else name }
    val url = "https://$host${address.substring(typedHost.length).removeSuffix("/")}"
    return url.takeIf { REVIEW_PAGE.matches(url) }
}

/** Whether [url] is a Common Sense review page (worth reading), as typed (see [normalizedReviewUrl]). */
fun isCommonSenseReviewUrl(url: String): Boolean = normalizedReviewUrl(url) != null
