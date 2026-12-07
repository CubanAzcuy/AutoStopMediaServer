package gives.robert.lgtv.commonsense.api

import gives.robert.lgtv.sdk.api.library.officialRatingAge

/**
 * The youngest age a title suits, by the first that says: your own age for it ([ownAge], set when
 * you disagree), then Common Sense's ([commonSenseAge]), then the age its MPAA or TV rating
 * ([officialRating]) stands for. Null when none says (an unrated title: age-limited sub accounts
 * hide it).
 */
fun suitableAge(officialRating: String?, commonSenseAge: Int?, ownAge: Int? = null): Int? =
    ownAge ?: commonSenseAge ?: officialRatingAge(officialRating)
