package gives.robert.lgtv.data.library.impl.rules

import gives.robert.lgtv.sdk.api.library.MediaItem

/**
 * One rule for which titles an account may see. Every account has every rule; a rule with
 * nothing to limit (no age limit, no time limit) keeps everything.
 */
internal interface TitleRule {
    /** Whether this rule drops anything for this account right now (random picks ask for extra when one does). */
    val limits: Boolean

    /** The titles of [titles] this account may see, in order. */
    suspend fun keep(titles: List<MediaItem>): List<MediaItem>
}
