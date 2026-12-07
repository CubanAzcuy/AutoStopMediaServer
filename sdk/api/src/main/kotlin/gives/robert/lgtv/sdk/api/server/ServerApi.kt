package gives.robert.lgtv.sdk.api.server

import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiResult
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds

/**
 * Reaching a server and signing in to it: everything before there's a session. Stateless: each
 * call takes what it needs (the server, the challenge, the account), so nothing is remembered
 * between calls.
 *
 * Every call returns an [ApiResult]: [ApiResult.Content] with the value, or [ApiResult.Error]
 * with an [ApiError] saying why. Calls don't throw (only coroutine cancellation passes through).
 */
interface ServerApi {
    val kind: ServerKind

    /** Which comes first for this kind of server. See [SignInFlow]. */
    val signInFlow: SignInFlow get() = SignInFlow.AddressFirst

    /**
     * Servers of this kind answering on the local network, emitted as they reply. The flow
     * completes normally after [window] (or sooner, once the search is done). It never throws: if
     * the search fails, the last item is an [ApiResult.Error]. Default: none.
     */
    fun discover(window: Duration = 4.seconds): Flow<ApiResult<DiscoveredServer>> = emptyFlow()

    /** Checks the server at [address] answers, and what it's called. */
    suspend fun connect(address: String): ApiResult<ServerInfo>

    /**
     * Starts a code-based sign-in. The user enters [SignInChallenge.code] at [SignInChallenge.url].
     * [server]: the server to sign in to ([SignInFlow.AddressFirst]); null to sign in to the
     * account first ([SignInFlow.AccountFirst]).
     */
    suspend fun startSignIn(server: ServerInfo?): ApiResult<SignInChallenge>

    /** Polls the sign-in: null until the user approves, then the [Session] (who signed in). */
    suspend fun checkSignIn(challenge: SignInChallenge): ApiResult<Session?>

    /** [SignInFlow.AccountFirst] only: the servers the signed-in [account] can use. */
    suspend fun accountServers(account: Session): ApiResult<List<AccountServer>> = ApiResult.Content(emptyList())

    /**
     * [SignInFlow.AccountFirst] only: connects to one of the [accountServers], trying its
     * addresses (same network first). Returns the server and the session to use on it.
     */
    suspend fun connect(account: Session, server: AccountServer): ApiResult<ServerSignIn> =
        ApiResult.Error(ApiError.NotFound(server.name))
}
