package gives.robert.lgtv.trakt.impl

/** Returned by the device-code step. Show [userCode] and [verificationUrl] to the user. */
data class TraktDeviceCode(
    val deviceCode: String,
    val userCode: String,
    val verificationUrl: String,
    val intervalSeconds: Int,
    val expiresInSeconds: Int,
)

/** A Trakt sign-in's tokens; the access token runs out after [expiresInSeconds]. */
data class TraktTokens(val accessToken: String, val refreshToken: String, val expiresInSeconds: Long)

/** Trakt couldn't be reached, or said no. */
open class TraktException(message: String, cause: Throwable? = null) : Exception(message, cause)

/** Device-code polling is too fast: wait longer between polls. */
class TraktSlowDownException : TraktException("Trakt asked to slow down")

/** The refresh token no longer works (access was revoked): only linking again helps. */
class TraktRevokedException : TraktException("Trakt access was revoked")
