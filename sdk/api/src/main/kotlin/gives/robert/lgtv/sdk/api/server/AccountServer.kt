package gives.robert.lgtv.sdk.api.server

/**
 * A server on the signed-in account ([SignInFlow.AccountFirst]). [owned]: the user's own rather
 * than shared with them. [addresses] (best first) and [accessToken] are what connecting uses;
 * screens only need [name].
 */
data class AccountServer(
    val id: String,
    val name: String,
    val owned: Boolean,
    val addresses: List<String>,
    val accessToken: String,
)
