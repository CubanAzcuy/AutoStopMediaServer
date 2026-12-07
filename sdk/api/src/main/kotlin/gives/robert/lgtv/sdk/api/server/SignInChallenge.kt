package gives.robert.lgtv.sdk.api.server

/**
 * A sign-in in progress. [code] is shown to the user; [url] is where they enter it (e.g. for a QR
 * code), or null. [pollId] is opaque. [serverUrl] is the server being signed in to (polling goes
 * there), or null for an account sign-in.
 */
data class SignInChallenge(
    val code: String,
    val pollId: String,
    val url: String? = null,
    val serverUrl: String? = null,
)
