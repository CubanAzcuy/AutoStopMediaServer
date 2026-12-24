package gives.robert.lgtv.feature.serveradd.impl

import dev.zacsweers.metro.Inject
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.server.AccountServer
import gives.robert.lgtv.sdk.api.server.DiscoveredServer
import gives.robert.lgtv.sdk.api.server.ServerApi
import gives.robert.lgtv.sdk.api.server.ServerInfo
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.api.server.SignInChallenge
import gives.robert.lgtv.sdk.api.server.SignInFlow
import gives.robert.lgtv.sdk.session.CompleteSignIn
import gives.robert.lgtv.sdk.session.MediaApis
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.Language
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.takeWhile

/** The Plex account that signed in: its [session], and its [servers] once listed. */
data class PlexAccount(val session: Session, val servers: List<AccountServer>)

/** Where adding a server is. Each step holds only what it needs; every one but [ChooseType] has the [api] it's adding with. */
sealed interface Step {
    data object ChooseType : Step

    /** Looking for servers on the network. */
    data class Discovering(val api: ServerApi, val loadingLines: List<String>, val destinationName: String) : Step

    /** Picking one of [servers]: found on the network, or the Plex [account]'s. */
    data class PickServer(val api: ServerApi, val servers: List<DiscoveredServer>, val account: PlexAccount?) : Step

    /** Typing an address. [error]: why the last try failed. */
    data class EnterAddress(val api: ServerApi, val address: String, val error: String? = null, val account: PlexAccount? = null) : Step

    /** Connecting to [address] and starting sign-in on it (the Plex [account]'s sign-in works there too). */
    data class Connecting(val api: ServerApi, val address: String, val account: PlexAccount? = null) : Step

    /** Plex: asking for a code to sign in to the account with. */
    data class StartingAccountSignIn(val api: ServerApi) : Step

    /** Plex: the account is signed in; asking for its servers. */
    data class ListingAccountServers(val api: ServerApi, val session: Session) : Step

    /** Plex: connecting to one of the account's servers (trying its addresses). */
    data class ConnectingAccountServer(val api: ServerApi, val account: PlexAccount, val server: AccountServer) : Step

    /** Showing the code until it's approved. [server]: the one it signs in to; null: the Plex account. [error]: it can't be any more. */
    data class PollingCode(val api: ServerApi, val server: ServerInfo?, val challenge: SignInChallenge, val error: String? = null) : Step

    /** Approved: saving the server and user, and starting the session. [shown]: what stays on screen. */
    data class Finishing(val api: ServerApi, val server: ServerInfo, val session: Session, val shown: ServerAddPanel) : Step

    data class SignedIn(val shown: ServerAddPanel) : Step
}

/** What the code and connecting panels name while signing in to the Plex account (no server yet). */
private const val ACCOUNT_NAME = "Plex"

/** Does each [Step]'s work and says which comes next. */
@Inject
class SignInSteps(
    private val apis: MediaApis,
    private val phrases: LoadingPhrases,
    private val completeSignIn: CompleteSignIn,
    private val pollInterval: Duration = 3.seconds,
) {

    companion object {
        /** What the address field starts with: `server.address` in local.properties, or nothing. */
        private const val PREFILL_ADDRESS = BuildConfig.SERVER_ADDRESS
    }

    // ── From the screen ────────────────────────────────────────────────────────────────────────

    /** The type was picked: Jellyfin finds the server first, Plex signs in to the account first. */
    fun first(kind: ServerKind): Step {
        val api = apis.server(kind)
        return when (api.signInFlow) {
            SignInFlow.AddressFirst -> Step.Discovering(
                api,
                loadingLines = phrases.phrases(Language.Japanese).shuffled(),
                destinationName = phrases.destination(Destination.AddServer, Language.Japanese),
            )
            SignInFlow.AccountFirst -> Step.StartingAccountSignIn(api)
        }
    }

    /** Another user on a [saved] server: Jellyfin connects to it; Plex signs in to the account, then connects to it. */
    fun addUserTo(saved: SavedServer): Step {
        val api = apis.server(saved.kind)
        return when (api.signInFlow) {
            SignInFlow.AddressFirst -> Step.Connecting(api, saved.baseUrl)
            SignInFlow.AccountFirst -> Step.StartingAccountSignIn(api)
        }
    }

    /** A server in the list: one of the Plex account's, or one found on the network. */
    fun picked(step: Step, server: DiscoveredServer): Step {
        val api = step.apiOrNull ?: return step
        val account = (step as? Step.PickServer)?.account
        val accountServer = account?.servers?.firstOrNull { it.id == server.id }
        return if (accountServer != null) Step.ConnectingAccountServer(api, account, accountServer) else Step.Connecting(api, server.address, account)
    }

    /** "Enter an address" instead of picking one. */
    fun enterAddress(step: Step): Step {
        val api = step.apiOrNull ?: return step
        return Step.EnterAddress(api, PREFILL_ADDRESS, account = (step as? Step.PickServer)?.account)
    }

    // ── The work ───────────────────────────────────────────────────────────────────────────────

    /**
     * Does [step]'s work and returns the step after it; null when it waits for the user.
     * [addingTo]: the saved server a user is being added to. [onFound]: a server answered, while discovering.
     */
    suspend fun next(step: Step, addingTo: String?, onFound: (DiscoveredServer) -> Unit): Step? = when (step) {
        is Step.Discovering -> discover(step, onFound)
        is Step.Connecting -> connect(step)
        is Step.StartingAccountSignIn -> when (val started = step.api.startSignIn(server = null)) {
            is ApiResult.Content -> Step.PollingCode(step.api, server = null, started.value)
            is ApiResult.Error -> Step.EnterAddress(step.api, "", started.type.message)
        }
        is Step.PollingCode -> if (step.error == null) poll(step) else null
        is Step.ListingAccountServers -> listAccountServers(step, addingTo)
        is Step.ConnectingAccountServer -> when (val connected = step.api.connect(step.account.session, step.server)) {
            is ApiResult.Content -> Step.Finishing(step.api, connected.value.server, connected.value.session, step.panel())
            is ApiResult.Error -> Step.EnterAddress(step.api, "", "${step.server.name}: ${connected.type.message}", step.account)
        }
        is Step.Finishing -> {
            completeSignIn.newSignIn(step.api.kind, step.server, step.session)
            Step.SignedIn(step.shown)
        }
        Step.ChooseType, is Step.PickServer, is Step.EnterAddress, is Step.SignedIn -> null
    }

    /** Searches the network until the search window is over. No answers (or a failed search): the address field. */
    private suspend fun discover(step: Step.Discovering, onFound: (DiscoveredServer) -> Unit): Step {
        val found = linkedMapOf<String, DiscoveredServer>()
        var failed = false
        step.api.discover().takeWhile { result ->
            when (result) {
                is ApiResult.Content -> {
                    found[result.value.id] = result.value
                    onFound(result.value)
                }
                is ApiResult.Error -> failed = true
            }
            !failed
        }.collect()
        return if (failed || found.isEmpty()) Step.EnterAddress(step.api, PREFILL_ADDRESS)
        else Step.PickServer(step.api, found.values.toList(), account = null)
    }

    /** Checks the address and starts sign-in on it; a failure goes back to the address with the reason. */
    private suspend fun connect(step: Step.Connecting): Step {
        val server = when (val connected = step.api.connect(step.address)) {
            is ApiResult.Content -> connected.value
            is ApiResult.Error -> return Step.EnterAddress(step.api, step.address, connected.type.message, step.account)
        }
        // Plex, already signed in to the account: that sign-in works on the server too, so no second code.
        if (step.account != null) return Step.Finishing(step.api, server, step.account.session.copy(baseUrl = server.baseUrl), step.panel())
        return when (val started = step.api.startSignIn(server)) {
            is ApiResult.Content -> Step.PollingCode(step.api, server, started.value)
            is ApiResult.Error -> Step.EnterAddress(step.api, step.address, started.type.message)
        }
    }

    /** Asks every [pollInterval] whether the code was approved. */
    private suspend fun poll(step: Step.PollingCode): Step {
        while (true) {
            delay(pollInterval)
            when (val result = step.api.checkSignIn(step.challenge)) {
                is ApiResult.Content -> {
                    val session = result.value ?: continue // not approved yet
                    return if (step.server != null) Step.Finishing(step.api, step.server, session, step.panel())
                    else Step.ListingAccountServers(step.api, session)
                }
                is ApiResult.Error -> return step.copy(error = result.type.message)
            }
        }
    }

    /** The account's servers: the one a user is being added to, or the only one, goes straight through; several show the list. */
    private suspend fun listAccountServers(step: Step.ListingAccountServers, addingTo: String?): Step {
        val servers = when (val listed = step.api.accountServers(step.session)) {
            is ApiResult.Content -> listed.value
            is ApiResult.Error -> return Step.EnterAddress(step.api, "", listed.type.message, PlexAccount(step.session, emptyList()))
        }
        val account = PlexAccount(step.session, servers)
        val wanted = addingTo?.let { url -> servers.firstOrNull { server -> server.addresses.any { address -> address.trimEnd('/') == url.trimEnd('/') } } }
        return when {
            wanted != null -> Step.ConnectingAccountServer(step.api, account, wanted)
            servers.isEmpty() -> Step.EnterAddress(step.api, "", "No servers on this Plex account", account)
            servers.size == 1 -> Step.ConnectingAccountServer(step.api, account, servers.single())
            else -> Step.PickServer(step.api, servers.map { it.toDiscovered() }, account)
        }
    }
}

/** The API it's adding with; null before the type is picked (and once it's done). */
private val Step.apiOrNull: ServerApi?
    get() = when (this) {
        Step.ChooseType, is Step.SignedIn -> null
        is Step.Discovering -> api
        is Step.PickServer -> api
        is Step.EnterAddress -> api
        is Step.Connecting -> api
        is Step.StartingAccountSignIn -> api
        is Step.ListingAccountServers -> api
        is Step.ConnectingAccountServer -> api
        is Step.PollingCode -> api
        is Step.Finishing -> api
    }

/** The step BACK goes to; null: leave the screen. Once a sign-in is being saved, it stays. */
internal fun Step.back(): Step? = when (this) {
    Step.ChooseType -> null
    is Step.Discovering, is Step.PickServer, is Step.EnterAddress, is Step.StartingAccountSignIn, is Step.ListingAccountServers -> Step.ChooseType
    is Step.Connecting -> Step.EnterAddress(api, address, account = account)
    is Step.ConnectingAccountServer ->
        if (account.servers.size > 1) Step.PickServer(api, account.servers.map { it.toDiscovered() }, account) else Step.ChooseType
    // The Plex account's code: back to the type picker. A server's: back to its address.
    is Step.PollingCode -> if (server == null) Step.ChooseType else Step.EnterAddress(api, server.baseUrl)
    is Step.Finishing, is Step.SignedIn -> this
}

/** What the screen shows for this step. [found]: the servers that have answered so far, while discovering. */
internal fun Step.panel(found: List<DiscoveredServer> = emptyList()): ServerAddPanel = when (this) {
    Step.ChooseType -> ServerAddPanel.ChooseType
    is Step.Discovering -> if (found.isEmpty()) ServerAddPanel.Searching(api.kind, loadingLines, destinationName) else ServerAddPanel.ServersFound(api.kind, found)
    is Step.PickServer -> ServerAddPanel.ServersFound(api.kind, servers)
    is Step.EnterAddress -> ServerAddPanel.EnterAddress(api.kind, address, error)
    is Step.Connecting -> ServerAddPanel.Connecting(api.kind, address)
    is Step.StartingAccountSignIn, is Step.ListingAccountServers -> ServerAddPanel.Connecting(checkNotNull(apiOrNull).kind, ACCOUNT_NAME)
    is Step.ConnectingAccountServer -> ServerAddPanel.Connecting(api.kind, server.name)
    is Step.PollingCode -> ServerAddPanel.SignInCode(api.kind, server?.name ?: ACCOUNT_NAME, challenge.code.toList(), challenge.url, error)
    is Step.Finishing -> shown
    is Step.SignedIn -> shown
}

/** An account server, shaped for the server list panel (the address is just the best one). */
private fun AccountServer.toDiscovered() = DiscoveredServer(id = id, name = name, address = addresses.firstOrNull().orEmpty())
