package gives.robert.lgtv.feature.serveradd.impl

import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.feature.main.api.Main
import gives.robert.lgtv.feature.serveradd.api.ServerAdd
import gives.robert.lgtv.feature.serveradd.impl.ServerAddPanel.ChooseType
import gives.robert.lgtv.feature.serveradd.impl.ServerAddPanel.Connecting
import gives.robert.lgtv.feature.serveradd.impl.ServerAddPanel.EnterAddress
import gives.robert.lgtv.feature.serveradd.impl.ServerAddPanel.Searching
import gives.robert.lgtv.feature.serveradd.impl.ServerAddPanel.ServersFound
import gives.robert.lgtv.feature.serveradd.impl.ServerAddPanel.SignInCode
import gives.robert.lgtv.feature.serverselect.api.ServerSelect
import gives.robert.lgtv.feature.settings.api.Settings
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.server.AccountServer
import gives.robert.lgtv.sdk.api.server.DiscoveredServer
import gives.robert.lgtv.sdk.api.server.ServerApi
import gives.robert.lgtv.sdk.api.server.ServerInfo
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.api.server.SignInChallenge
import gives.robert.lgtv.sdk.api.server.SignInFlow
import gives.robert.lgtv.sdk.api.then
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.MediaApis
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.storage.api.ServerStore
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.Language
import gives.robert.lgtv.ui.loading.LoadingPhrases
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.onCompletion
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

/**
 * Adding a server, all on one screen: pick the type, find it on the network (Jellyfin) or type
 * its address, connect, then approve a code. Saves the server and the signed-in user to
 * [ServerStore], starts their session ([SignInManager]) and opens Main with that server's users behind it.
 *
 * Deep link: [ServerAdd.baseUrl] (a saved server) adds a user to it, starting at its sign-in code;
 * Back from anywhere then leaves the screen.
 *
 * Order: [onStart] and the work it sets off (polling the code while [Internal.challenge] is
 * set), then [onEvent] and its handlers with their work (keyed jobs, [Work]) in the order it lists
 * them, then [toUiState].
 */
@ContributesIntoMap(AppScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(ServerAddPresenter::class)
@Inject
class ServerAddPresenter(
    private val apis: MediaApis,
    private val phrases: LoadingPhrases,
    private val store: ServerStore,
    private val signInManager: SignInManager,
    private val pollInterval: Duration = 3.seconds,
) : StatefulPresenter<ServerAddEvent, ServerAddState, ServerAddPresenter.Internal>(Internal()) {

    companion object {
        /** What the address field starts with. TODO: dev convenience (Rob's server); set back to "" before release. */
        private const val PrefillAddress = "192.168.0.99:30013"

        /** What the code and connecting panels name while signing in to the Plex account (no server yet). */
        private const val AccountSignInName = "Plex"
    }

    /** Everything the presenter tracks. [ServerAddState] is the part the screen sees. */
    data class Internal(
        val background: ServerKind = ServerKind.JELLYFIN,
        val panel: ServerAddPanel = ChooseType,
        /** The server API for the type being added, made when the type is picked. */
        val api: ServerApi? = null,
        /** The server that answered connect(), once it has. */
        val server: ServerInfo? = null,
        /** The sign-in being polled, while the code shows. Clearing it stops polling. */
        val challenge: SignInChallenge? = null,
        /** Plex: the account sign-in, before a server is picked. */
        val account: Session? = null,
        /** Plex: the account's servers, once listed. */
        val accountServers: List<AccountServer> = emptyList(),
        /** Where BACK goes from [Connecting], when it isn't the address field. */
        val connectingBack: ServerAddPanel? = null,
        /** Deep link: the saved server a user is being added to. Back leaves the screen. */
        val existing: String? = null,
    )

    /** Background work. Starting a key again replaces the one running; BACK cancels by key. */
    private enum class Work { Discovery, Connect, Finish, AddUser }

    // ── Start ────────────────────────────────────────────────────────────────────────────────────────

    private val actions = ServerAddActions(
        onTypePicked = { sink(ServerAddEvent.TypePicked(it)) },
        onTypeHovered = { sink(ServerAddEvent.TypeHovered(it)) },
        onServerPicked = { sink(ServerAddEvent.ServerPicked(it)) },
        onEnterAddress = { sink(ServerAddEvent.EnterAddressClicked) },
        onAddressChanged = { sink(ServerAddEvent.AddressChanged(it)) },
        onConnect = { sink(ServerAddEvent.ConnectClicked) },
        onBack = { sink(ServerAddEvent.BackPressed) },
        onSettings = { sink(ServerAddEvent.SettingsClicked) },
    )

    override suspend fun PresenterScope<Internal>.onStart() {
        // Polls while there's a challenge; restarts for a new one, stops when it's cleared (BACK, success, error).
        whileSet({ it.challenge }) { challenge -> pollSignIn(challenge) }
        // Deep link: adding a user to a saved server skips straight to its sign-in (once).
        (navKey as? ServerAdd)?.baseUrl?.let { baseUrl -> launchOnce(Work.AddUser) { addUser(baseUrl) } }
    }

    // ── Self mutations: work started by onStart and what it leads to ─────────────────────────────────

    /**
     * Deep link: signs another user in to the saved server at [baseUrl]. Jellyfin connects and
     * shows that server's code; Plex signs in to the account, then connects to that server.
     */
    private suspend fun PresenterScope<Internal>.addUser(baseUrl: String) {
        val saved = store.server(baseUrl) ?: return // not saved (any more): stay on the type picker
        val api = apis.server(saved.kind)
        updateInternal { copy(background = saved.kind, api = api, existing = baseUrl) }
        when (api.signInFlow) {
            SignInFlow.AddressFirst -> connect(baseUrl)
            SignInFlow.AccountFirst -> signInToAccount(api)
        }
    }

    /**
     * Asks the server every [pollInterval] whether [challenge] was approved. Runs only while it's
     * the current challenge (the watcher cancels it otherwise).
     */
    private suspend fun PresenterScope<Internal>.pollSignIn(challenge: SignInChallenge) {
        val api = internalState.api ?: return
        while (true) {
            delay(pollInterval)
            when (val result = api.checkSignIn(challenge)) {
                is ApiResult.Content -> {
                    val session = result.value ?: continue // not approved yet
                    // Its own job: clearing the challenge stops this watcher, which would cancel
                    // anything still running in it (like the pause before leaving).
                    launch(Work.Finish) { signedIn(api, session) }
                    return
                }
                is ApiResult.Error -> {
                    updateInternal {
                        val shown = panel as? SignInCode ?: return@updateInternal copy(challenge = null)
                        copy(panel = shown.copy(error = result.type.message), challenge = null)
                    }
                    return
                }
            }
        }
    }

    /**
     * A code was approved. On a server: save and leave. On the Plex account (no server yet): list
     * its servers; one goes straight through, several show the list, none goes to the address.
     */
    private suspend fun PresenterScope<Internal>.signedIn(api: ServerApi, session: Session) {
        if (internalState.server != null) {
            saveSignIn(api, session)
            finish(api, session)
            return
        }

        val kind = api.kind
        updateInternal { copy(challenge = null, account = session, panel = Connecting(kind, AccountSignInName)) }
        when (val result = api.accountServers(session)) {
            is ApiResult.Content -> {
                val servers = result.value
                updateInternal { copy(accountServers = servers) }
                // Deep link: the saved server, if the account has it.
                val existing = internalState.existing
                val wanted = existing?.let { url -> servers.firstOrNull { server -> server.addresses.any { address -> address.trimEnd('/') == url.trimEnd('/') } } }
                if (wanted != null) {
                    connectAccountServer(wanted)
                    return
                }
                when (servers.size) {
                    0 -> updateInternal { copy(panel = EnterAddress(kind, "", "No servers on this Plex account")) }
                    1 -> connectAccountServer(servers.single())
                    else -> updateInternal { copy(panel = ServersFound(kind, servers.map { it.toDiscovered() })) }
                }
            }
            is ApiResult.Error -> updateInternal { copy(panel = EnterAddress(kind, "", result.type.message)) }
        }
    }

    /** Plex: connects to one of the account's servers (trying its addresses), then saves and leaves. */
    private suspend fun PresenterScope<Internal>.connectAccountServer(server: AccountServer) {
        val api = internalState.api ?: return
        val account = internalState.account ?: return
        val kind = api.kind
        updateInternal {
            // BACK from here returns to the list when there is one.
            val back = if (accountServers.size > 1) ServersFound(kind, accountServers.map { it.toDiscovered() }) else ChooseType
            copy(panel = Connecting(kind, server.name), connectingBack = back)
        }
        when (val result = api.connect(account, server)) {
            is ApiResult.Content -> {
                val (info, session) = result.value
                updateInternal { copy(server = info, connectingBack = null) }
                saveSignIn(api, session)
                finish(api, session)
            }
            is ApiResult.Error -> updateInternal {
                copy(panel = EnterAddress(kind, "", "${server.name}: ${result.type.message}"), connectingBack = null)
            }
        }
    }

    /**
     * Starts the signed-in user's session, then after a beat opens Main with this server's users
     * behind it (Back from Main goes there).
     */
    private suspend fun PresenterScope<Internal>.finish(api: ServerApi, session: Session) {
        val server = internalState.server
        updateInternal { copy(challenge = null) }
        signInManager.signIn(PrimaryAccountOwner(api.kind, server?.name ?: AccountSignInName, session))
        delay(333.milliseconds)
        navigator.goTo(Main())
    }

    /** Remembers the server and, when the server says who signed in, the user. */
    private suspend fun PresenterScope<Internal>.saveSignIn(api: ServerApi, session: Session) {
        val server = internalState.server ?: return
        store.saveServer(server.baseUrl, api.kind, server.name)
        session.user?.let { user ->
            store.saveUser(server.baseUrl, user.id, user.name, user.imageUrl, session.accessToken)
        }
    }

    // ── Events in ────────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onEvent(event: ServerAddEvent) {
        when (event) {
            is ServerAddEvent.TypeHovered -> updateInternal { copy(background = event.kind) }
            is ServerAddEvent.TypePicked -> typePicked(event.kind)
            is ServerAddEvent.ServerPicked -> serverPicked(event.server)
            ServerAddEvent.EnterAddressClicked -> enterAddress()
            is ServerAddEvent.AddressChanged -> addressChanged(event.value)
            ServerAddEvent.ConnectClicked -> connectClicked()
            ServerAddEvent.BackPressed -> back()
            ServerAddEvent.SettingsClicked -> navigator.push(Settings)
        }
    }

    // ── Handlers + work, in the order onEvent lists them ─────────────────────────────────────────────

    private suspend fun PresenterScope<Internal>.typePicked(kind: ServerKind) {
        val api = apis.server(kind)
        updateInternal {
            copy(
                background = kind, api = api, server = null, challenge = null,
                account = null, accountServers = emptyList(), connectingBack = null,
            )
        }
        when (api.signInFlow) {
            // Jellyfin: find the server first, then sign in on it.
            SignInFlow.AddressFirst -> launch(Work.Discovery) { discover(api, kind) }
            // Plex: sign in to the account first; it lists the servers after.
            SignInFlow.AccountFirst -> launch(Work.Connect) { signInToAccount(api) }
        }
    }

    /**
     * Searches the network, showing the departure board, then the servers that answer. No answers
     * (or a failed search) goes to the address field.
     */
    private suspend fun PresenterScope<Internal>.discover(api: ServerApi, kind: ServerKind) {
        val loadingLines = phrases.phrases(Language.Japanese).shuffled()
        val destinationName = phrases.destination(Destination.AddServer, Language.Japanese)
        updateInternal { copy(panel = Searching(kind, loadingLines, destinationName)) }

        api.discover()
            // Each result becomes a change to apply; updateInternal applies it to the latest internal state.
            .map { result ->
                when (result) {
                    is ApiResult.Content -> { s: Internal ->
                        val found = (s.panel as? ServersFound)?.servers.orEmpty()
                        val servers = (found.filterNot { it.id == result.value.id }) + result.value
                        s.copy(panel = ServersFound(kind, servers))
                    }
                    is ApiResult.Error -> { s: Internal -> s.copy(panel = EnterAddress(kind, PrefillAddress)) }
                }
            }
            .onCompletion { cause ->
                // Search window over with nothing found (still Searching) → the address field.
                if (cause == null) updateInternal {
                    if (panel is Searching) copy(panel = EnterAddress(kind, PrefillAddress)) else this
                }
            }
            .collect { change -> updateInternal(change) }
    }

    /**
     * Plex: shows a code for the account (no server yet). Setting the challenge starts polling, as
     * for Jellyfin; once approved, [signedIn] lists the account's servers.
     */
    private suspend fun PresenterScope<Internal>.signInToAccount(api: ServerApi) {
        val kind = api.kind
        updateInternal { copy(panel = Connecting(kind, AccountSignInName), connectingBack = ChooseType) }
        val result = api.startSignIn(server = null)
        updateInternal {
            when (result) {
                is ApiResult.Content -> copy(
                    panel = SignInCode(kind, AccountSignInName, result.value.code.toList(), result.value.url),
                    challenge = result.value,
                    connectingBack = null,
                )
                is ApiResult.Error -> copy(panel = EnterAddress(kind, "", result.type.message), connectingBack = null)
            }
        }
    }

    /** A server in the list: one of the Plex account's, or one found on the network. */
    private fun PresenterScope<Internal>.serverPicked(picked: DiscoveredServer) {
        val accountServer = internalState.accountServers.firstOrNull { it.id == picked.id }
        if (accountServer != null) launch(Work.Connect) { connectAccountServer(accountServer) }
        else connect(picked.address)
    }

    /**
     * Checks [address] and starts sign-in, showing the code; a failure goes back to the address
     * with the reason. Setting the challenge is what starts polling (see [onStart]).
     */
    private fun PresenterScope<Internal>.connect(address: String) = launch(Work.Connect) {
        val api = internalState.api ?: return@launch
        val kind = api.kind
        cancel(Work.Discovery)
        updateInternal { copy(panel = Connecting(kind, address), connectingBack = null) }

        // Plex, already signed in to the account (typed an address instead of picking from the
        // list): the account's sign-in works on the server too, so no second code.
        val account = internalState.account
        if (account != null) {
            when (val result = api.connect(address)) {
                is ApiResult.Content -> {
                    updateInternal { copy(server = result.value) }
                    signedIn(api, account.copy(baseUrl = result.value.baseUrl))
                }
                is ApiResult.Error -> updateInternal { copy(panel = EnterAddress(kind, address, result.type.message)) }
            }
            return@launch
        }

        var server: ServerInfo? = null
        val result = api.connect(address).then { info ->
            server = info
            api.startSignIn(info)
        }
        updateInternal {
            when (result) {
                is ApiResult.Content -> copy(
                    panel = SignInCode(kind, server?.name ?: address, result.value.code.toList(), result.value.url),
                    server = server,
                    challenge = result.value,
                )
                is ApiResult.Error -> copy(panel = EnterAddress(kind, address, result.type.message))
            }
        }
    }

    private suspend fun PresenterScope<Internal>.enterAddress() {
        cancel(Work.Discovery)
        updateInternal { copy(panel = EnterAddress(panel.kindOr(background), PrefillAddress)) }
    }

    private suspend fun PresenterScope<Internal>.addressChanged(value: String) {
        updateInternal {
            val current = panel as? EnterAddress ?: return@updateInternal this
            copy(panel = current.copy(address = value, error = null))
        }
    }

    private fun PresenterScope<Internal>.connectClicked() {
        val address = (internalState.panel as? EnterAddress)?.address?.trim().orEmpty()
        if (address.isNotEmpty()) connect(address)
    }

    private suspend fun PresenterScope<Internal>.back() {
        // Deep link (adding a user): there's nothing to step back to, so Back leaves.
        if (internalState.existing != null) {
            cancel(Work.Connect)
            updateInternal { copy(challenge = null) }
            navigator.back()
            return
        }
        when (val panel = internalState.panel) {
            ChooseType -> navigator.back()
            is Searching, is ServersFound, is EnterAddress -> {
                cancel(Work.Discovery)
                updateInternal { copy(panel = ChooseType, api = null) }
            }
            is Connecting -> {
                cancel(Work.Connect)
                updateInternal {
                    copy(panel = connectingBack ?: EnterAddress(panel.kind, panel.address), connectingBack = null)
                }
            }
            // Clearing the challenge is all it takes: the watcher in onStart stops polling.
            is SignInCode -> updateInternal {
                when (server) {
                    // Plex account code (no server yet): back to the type picker.
                    null -> copy(panel = ChooseType, api = null, challenge = null)
                    else -> copy(panel = EnterAddress(panel.kind, server.baseUrl), challenge = null)
                }
            }
        }
    }

    // ── Internal state out ───────────────────────────────────────────────────────────────────────────

    override fun Internal.toUiState() = ServerAddState(background = background, panel = panel, actions = actions)
}

/** An account server, shaped for the server list panel (the address is just the best one). */
private fun AccountServer.toDiscovered() = DiscoveredServer(id = id, name = name, address = addresses.firstOrNull().orEmpty())

/** The server type a panel is about, or [fallback] for the type picker. */
private fun ServerAddPanel.kindOr(fallback: ServerKind): ServerKind = when (this) {
    ChooseType -> fallback
    is Searching -> kind
    is ServersFound -> kind
    is EnterAddress -> kind
    is Connecting -> kind
    is SignInCode -> kind
}
