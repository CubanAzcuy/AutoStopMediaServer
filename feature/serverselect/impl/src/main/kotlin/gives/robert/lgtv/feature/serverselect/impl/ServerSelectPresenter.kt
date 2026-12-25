package gives.robert.lgtv.feature.serverselect.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.navigation3.runtime.NavKey
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.feature.main.api.Main
import gives.robert.lgtv.feature.serveradd.api.ServerAdd
import gives.robert.lgtv.feature.serverselect.api.ServerSelect
import gives.robert.lgtv.feature.serverselect.impl.ServerSelectEvent.*
import gives.robert.lgtv.feature.settings.api.Settings
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.StartedOnceEffect
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.presenter.rememberRetainedScope
import gives.robert.lgtv.sdk.session.CompleteSignIn
import gives.robert.lgtv.storage.api.AccountLockStore
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.ServerStore
import gives.robert.lgtv.ui.avatarColorFor
import gives.robert.lgtv.ui.board.BoardAccent
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.rememberLoadingMessage
import kotlinx.coroutines.launch

@ContributesIntoMap(AppScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(ServerSelectPresenter::class)
@Inject
class ServerSelectPresenter(
    private val store: ServerStore,
    private val completeSignIn: CompleteSignIn,
    /** A user with a PIN is only signed in from the Accounts screen, which asks for it. */
    private val locks: AccountLockStore,
    private val phrases: LoadingPhrases,
) : Presenter<ServerSelectEvent, ServerSelectState> {

    /** Where the screen is. The saved users are kept here, with their tokens; the screen only sees [DisplayUser]. */
    private sealed interface Step {
        data object Loading : Step
        data object PickServer : Step
        data class PickUser(val server: SavedServer, val users: List<SavedUser>) : Step
    }

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<ServerSelectState, ServerSelectEvent> {
        var servers by rememberRetained { mutableStateOf<List<SavedServer>>(emptyList()) }
        var step by rememberRetained { mutableStateOf<Step>(Step.Loading) }
        val scope = rememberRetainedScope()

        // First time only: coming back to this screen keeps the list it had.
        StartedOnceEffect {
            servers = store.servers()
            step = Step.PickServer
            // Deep link: straight on to that server's users.
            (key as? ServerSelect)?.baseUrl?.let { linked -> usersOf(servers, linked) }?.let { users -> step = users }
        }

        val eventSink = rememberEventSink<ServerSelectEvent> { event ->
            when (event) {
                ServerSelectEvent.AddServerClicked -> navigator.push(ServerAdd())
                is ServerSelectEvent.SelectServerClicked -> scope.launch { usersOf(servers, event.baseUrl)?.let { users -> step = users } }
                // Adding a user is ServerAdd's sign-in, deep linked to this server.
                is ServerSelectEvent.AddUserClicked -> navigator.push(ServerAdd(event.baseUrl))
                // A token the server no longer accepts ends the session on the first call and comes
                // back here (see SignInManager.rejected).
                is ServerSelectEvent.SelectUserClicked -> {
                    val picking = step as? Step.PickUser
                    val user = picking?.users?.firstOrNull { user -> user.userId == event.userId }
                    if (user != null) scope.launch {
                        // This screen can't ask for a PIN, so it never signs in an account that has one.
                        if (locks.pin(picking.server.baseUrl, user.userId) != null) return@launch
                        completeSignIn.savedUser(picking.server, user)
                        navigator.goTo(Main())
                    }
                }
                // From a server's users: back to the server list. From the list: leave (nothing, if it's the root).
                ServerSelectEvent.BackPressed -> if (step is Step.PickUser) step = Step.PickServer else navigator.back()
                ServerSelectEvent.SettingsClicked -> navigator.push(Settings)
            }
        }

        return Screen(
            ServerSelectState(
                loadingMessage = rememberLoadingMessage(phrases, Destination.SelectServer, BoardAccent.Jellyfin, loading = step == Step.Loading),
                panel = when (val now = step) {
                    Step.Loading -> null
                    Step.PickServer -> SelectMediaLibPanel.SelectingServer(servers.map { it.toDisplay() })
                    is Step.PickUser -> SelectMediaLibPanel.SelectingUser(now.server.toDisplay(), now.users.map { it.toDisplay() })
                },
            ),
            eventSink,
        )
    }

    /** The step that picks one of a server's users; null if that server isn't saved. */
    private suspend fun usersOf(servers: List<SavedServer>, baseUrl: String): Step.PickUser? =
        servers.firstOrNull { server -> server.baseUrl == baseUrl }?.let { server -> Step.PickUser(server, store.users(baseUrl)) }
}

private fun SavedServer.toDisplay() = DisplayServer(baseUrl = baseUrl, name = name, kind = kind)

private fun SavedUser.toDisplay() = DisplayUser(
    userId = userId,
    userName = userName,
    imageUrl = imageUrl,
    fallbackColor = avatarColorFor(userId),
)
