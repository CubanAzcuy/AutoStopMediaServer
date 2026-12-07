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

    /**
     * The code panel while linking (null: no panel): its button cancels ([onCancel]), or after a
     * failure starts again ([onRetry]); BACK is [onCancel].
     */
    fun panel(link: TraktLink, onCancel: () -> Unit, onRetry: () -> Unit): Panel? = when (link) {
        TraktLink.Starting -> Panel("Link Trakt", "Asking Trakt for a code…", code = null, url = null, actionLabel = "Cancel", onAction = onCancel, onClose = onCancel)
        is TraktLink.Waiting -> Panel(
            title = "Link Trakt",
            message = "On your phone, go to ${link.url.removePrefix("https://")} (or scan the code) and enter:",
            code = link.userCode,
            url = link.url,
            actionLabel = "Cancel",
            onAction = onCancel,
            onClose = onCancel,
        )
        is TraktLink.Failed -> Panel("Link Trakt", "Couldn't link: ${link.message}", code = null, url = null, actionLabel = "Try again", onAction = onRetry, onClose = onCancel)
        else -> null
    }

    /** The code panel: words, the code and its page, and what its button and BACK do. */
    data class Panel(
        val title: String,
        val message: String,
        val code: String?,
        val url: String?,
        val actionLabel: String,
        val onAction: () -> Unit,
        val onClose: () -> Unit,
    )
}
