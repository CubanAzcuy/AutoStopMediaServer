package gives.robert.lgtv.sdk.api.user

/**
 * A user (profile) on a server. [imageUrl] is their avatar, ready to load (no extra headers), or
 * null if they haven't set one. [requiresPin]: switching to them needs a PIN or password.
 */
data class UserProfile(
    val id: String,
    val name: String,
    val requiresPin: Boolean,
    val imageUrl: String? = null,
)
