package gives.robert.lgtv.feature.main.api

import gives.robert.lgtv.trakt.api.TraktLink

/**
 * The words for an account's Trakt link, for the settings row (the gear, for the signed-in
 * account; Parental controls, for a sub account) and the code panel.
 */
object TraktText {
    const val ROW_LABEL = "Trakt"

    /** The row's second line: where the link stands, and what OK does. */
    fun rowDetail(link: TraktLink): String = when (link) {
        TraktLink.Unavailable -> "Not set up in this build (needs trakt.clientId)"
        TraktLink.NotLinked -> "Track what's watched: OK links a Trakt account"
        TraktLink.Starting, is TraktLink.Waiting -> "Linking…"
        is TraktLink.Linked -> "Linked as ${link.username}: OK unlinks"
        is TraktLink.Failed -> "Couldn't link: ${link.message}"
    }

    /** The code panel while linking; null: no panel. */
    fun panel(link: TraktLink): Panel? = when (link) {
        TraktLink.Starting -> Panel("Link Trakt", "Asking Trakt for a code…")
        is TraktLink.Waiting -> Panel(
            title = "Link Trakt",
            message = "On your phone, go to ${link.url.removePrefix("https://")} (or scan the code) and enter:",
            code = link.userCode,
            url = link.url,
        )
        is TraktLink.Failed -> Panel("Link Trakt", "Couldn't link: ${link.message}", failed = true)
        else -> null
    }

    /** The code panel: words, the code and its page. Its button cancels, or after it [failed] tries again. */
    data class Panel(
        val title: String,
        val message: String,
        val code: String? = null,
        val url: String? = null,
        val failed: Boolean = false,
    )
}
