package gives.robert.lgtv.navigation

/**
 * Opens a web link in another app (a YouTube trailer in the YouTube app). For presenters, which
 * have no Android context; the app provides it.
 */
interface ExternalLinks {
    /** Opens [url]; false when no app on the box can open it. */
    fun open(url: String): Boolean
}
