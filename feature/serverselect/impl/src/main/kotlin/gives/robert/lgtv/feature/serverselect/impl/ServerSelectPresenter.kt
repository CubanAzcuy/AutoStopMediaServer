package gives.robert.lgtv.feature.serverselect.impl

import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.feature.main.api.Main
import gives.robert.lgtv.feature.serveradd.api.ServerAdd
import gives.robert.lgtv.feature.serverselect.api.ServerSelect
import gives.robert.lgtv.feature.serverselect.impl.ServerSelectEvent.*
import gives.robert.lgtv.feature.serverselect.impl.ServerSelectPresenter.SelectMediaLibStep.*
import gives.robert.lgtv.feature.settings.api.Settings
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.ServerStore
import gives.robert.lgtv.ui.avatarColorFor
import gives.robert.lgtv.ui.board.BoardAccent
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message

@ContributesIntoMap(AppScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(ServerSelectPresenter::class)
@Inject
class ServerSelectPresenter(
    private val store: ServerStore,
    private val signInManager: SignInManager,
    private val phrases: LoadingPhrases,
) : StatefulPresenter<ServerSelectEvent, ServerSelectState, ServerSelectPresenter.Internal>(Internal()) {

    /**
     * Everything the presenter tracks. The saved servers and the shown server's users are kept here
     * by id (in their saved order), with their tokens; the screen only ever sees [DisplayServer] /
     * [DisplayUser], and its events carry ids that are looked up here.
     */
    data class Internal(
        /** Saved servers by base URL. */
        val servers: Map<String, SavedServer> = emptyMap(),
        /** The selected server's saved users by user id. */
        val users: Map<String, SavedUser> = emptyMap(),
        val selectMediaLibStep: SelectMediaLibStep = Loading,
    )

    sealed interface SelectMediaLibStep {
        data object Loading : SelectMediaLibStep
        data object SelectingServer : SelectMediaLibStep
        data class SelectingUser(val baseUrl: String) : SelectMediaLibStep
    }

    /** Background work, by key. */
    private enum class Work { Load }

    // ── Callbacks: made once, so every state holds the same instances ─────────────────────────────

    private val onAddServerClick: () -> Unit = { sink(AddServerClicked) }
    private val onSelectServerClick: (DisplayServer) -> Unit = { sink(SelectServerClicked(it.baseUrl)) }
    private val onAddUserClick: (DisplayServer) -> Unit = { sink(AddUserClicked(it.baseUrl)) }
    private val onSelectUserClick: (DisplayServer, DisplayUser) -> Unit = { server, user ->
        sink(SelectUserClicked(server.baseUrl, user.userId))
    }
    private val onSwitchServerClick: () -> Unit = { sink(BackPressed) }
    private val onBack: () -> Unit = { sink(BackPressed) }
    private val onSettings: () -> Unit = { sink(SettingsClicked) }

    // ── Start ──────────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onStart() {
        // First time only: coming back to this screen keeps the list it had.
        launchOnce(Work.Load) { loadServers() }
    }

    // ── Self mutations ─────────────────────────────────────────────────────────────────────────────

    /**
     * Reads the saved servers and shows them to pick from. Deep link ([ServerSelect.baseUrl]): goes
     * straight on to that server's users.
     */
    private suspend fun PresenterScope<Internal>.loadServers() {
        val servers = store.servers().associateBy { it.baseUrl }
        updateInternal { copy(servers = servers, selectMediaLibStep = SelectingServer) }
        val linked = (navKey as? ServerSelect)?.baseUrl
        if (linked != null && linked in servers) serverSelected(linked)
    }

    // ── Events in ──────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onEvent(event: ServerSelectEvent) {
        when (event) {
            AddServerClicked -> navigator.push(ServerAdd())
            is SelectServerClicked -> serverSelected(event.baseUrl)
            // Adding a user is ServerAdd's sign-in, deep linked to this server.
            is AddUserClicked -> navigator.push(ServerAdd(event.baseUrl))
            is SelectUserClicked -> userSelected(event.baseUrl, event.userId)
            BackPressed -> back()
            SettingsClicked -> navigator.push(Settings)
        }
    }

    // ── Handlers + work ────────────────────────────────────────────────────────────────────────────

    /** Shows the users saved for the server at [baseUrl]. */
    private suspend fun PresenterScope<Internal>.serverSelected(baseUrl: String) {
        val users = store.users(baseUrl).associateBy { it.userId }
        updateInternal { copy(users = users, selectMediaLibStep = SelectingUser(baseUrl)) }
    }

    /**
     * Signs the picked user in with their saved token (a fresh session: the last user's caches go)
     * and opens Main on top; Back returns here. A token the server no longer accepts ends the
     * session on the first call and comes back here (see SignInManager.rejected).
     */
    private suspend fun PresenterScope<Internal>.userSelected(baseUrl: String, userId: String) {
        val server = internalState.servers[baseUrl] ?: return
        val user = internalState.users[userId] ?: return
        store.touchUser(baseUrl = server.baseUrl, userId = user.userId)
        signInManager.signIn(PrimaryAccountOwner(server, user))
        navigator.goTo(Main())
    }

    /** From a server's users: back to the server list. From the list: leave (nothing, if it's the root). */
    private suspend fun PresenterScope<Internal>.back() {
        when (internalState.selectMediaLibStep) {
            is SelectingUser -> updateInternal { copy(users = emptyMap(), selectMediaLibStep = SelectingServer) }
            else -> navigator.back()
        }
    }

    // ── Internal state out ─────────────────────────────────────────────────────────────────────────

    override fun Internal.toUiState() = ServerSelectState(
        loadingMessage = phrases.message(Destination.SelectServer, BoardAccent.Jellyfin)
            .takeIf { selectMediaLibStep == Loading },
        onBack = onBack,
        onSettings = onSettings,
        panel = when (val step = selectMediaLibStep) {
            Loading -> null
            SelectingServer -> SelectMediaLibPanel.SelectingServer(
                servers = servers.values.map { it.toDisplay() },
                onAddServerClick = onAddServerClick,
                onSelectServerClick = onSelectServerClick,
            )
            is SelectingUser -> servers[step.baseUrl]?.let { server ->
                SelectMediaLibPanel.SelectingUser(
                    selectedServer = server.toDisplay(),
                    users = users.values.map { it.toDisplay() },
                    onAddUserClick = onAddUserClick,
                    onSelectUserClick = onSelectUserClick,
                    onSwitchServerClick = onSwitchServerClick,
                )
            }
        },
    )
}

private fun SavedServer.toDisplay() = DisplayServer(baseUrl = baseUrl, name = name, kind = kind)

private fun SavedUser.toDisplay() = DisplayUser(
    userId = userId,
    userName = userName,
    imageUrl = imageUrl,
    fallbackColor = avatarColorFor(userId),
)
