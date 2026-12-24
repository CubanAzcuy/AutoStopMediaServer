package gives.robert.lgtv.feature.serveradd.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.navigation3.runtime.NavKey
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
import gives.robert.lgtv.feature.settings.api.Settings
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.StartedEffect
import gives.robert.lgtv.presenter.StartedOnceEffect
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.sdk.api.server.DiscoveredServer
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.storage.api.ServerStore
import kotlin.time.Duration.Companion.milliseconds
import kotlinx.coroutines.delay

/**
 * Adding a server, all on one screen: pick the type, find it on the network (Jellyfin) or type
 * its address, connect, then approve a code. Saves the server and the signed-in user to
 * [ServerStore], starts their session ([SignInManager]) and opens Main with that server's users behind it.
 *
 * Deep link: [ServerAdd.baseUrl] (a saved server) adds a user to it, starting at its sign-in code;
 * Back from anywhere then leaves the screen.
 *
 * It's a state machine: a [Step] says where it is and holds only what that step has. [SignInSteps]
 * does the current step's work and says which comes next; changing step (BACK) stops that work.
 */
@ContributesIntoMap(AppScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(ServerAddPresenter::class)
@Inject
class ServerAddPresenter(
    private val store: ServerStore,
    private val steps: SignInSteps,
) : Presenter<ServerAddEvent, ServerAddState> {

    companion object {
        /** After signing in, the code stays up for a beat before Main opens. */
        private val BEFORE_LEAVING = 333.milliseconds
    }

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<ServerAddState, ServerAddEvent> {
        val linked = (key as? ServerAdd)?.baseUrl
        var step by rememberRetained { mutableStateOf<Step>(Step.ChooseType) }
        var background by rememberRetained { mutableStateOf(ServerKind.JELLYFIN) }
        // Deep link: the saved server a user is being added to. Back then leaves the screen.
        var addingTo by rememberRetained { mutableStateOf<String?>(null) }
        // Servers found so far, while they're being looked for.
        var found by rememberRetained { mutableStateOf<List<DiscoveredServer>>(emptyList()) }
        // BACK out of the screen: its work stops now, not once it has animated away.
        var leaving by remember { mutableStateOf(false) }

        // Deep link: straight to that server's sign-in. Not saved (any more): stays on the type picker.
        StartedOnceEffect {
            val saved = linked?.let { baseUrl -> store.server(baseUrl) } ?: return@StartedOnceEffect
            background = saved.kind
            addingTo = saved.baseUrl
            step = steps.addUserTo(saved)
        }
        // The current step's work. It stops when the step changes, and starts again when the screen is back.
        // (Read before the effect: it starts a moment later, when `step` may already be the next one.)
        val now = step
        StartedEffect(now, leaving) {
            if (leaving) return@StartedEffect
            when (now) {
                is Step.SignedIn -> {
                    delay(BEFORE_LEAVING)
                    navigator.goTo(Main())
                }
                else -> steps.next(now, addingTo, onFound = { server -> found = found.filterNot { it.id == server.id } + server })
                    ?.let { next -> step = next }
            }
        }

        val eventSink = rememberEventSink<ServerAddEvent> { event ->
            when (event) {
                is ServerAddEvent.TypeHovered -> background = event.kind
                is ServerAddEvent.TypePicked -> {
                    background = event.kind
                    found = emptyList()
                    step = steps.first(event.kind)
                }
                is ServerAddEvent.ServerPicked -> step = steps.picked(step, event.server)
                ServerAddEvent.EnterAddressClicked -> step = steps.enterAddress(step)
                is ServerAddEvent.AddressChanged -> (step as? Step.EnterAddress)?.let { now -> step = now.copy(address = event.value, error = null) }
                ServerAddEvent.ConnectClicked -> (step as? Step.EnterAddress)?.let { now ->
                    val address = now.address.trim()
                    if (address.isNotEmpty()) step = Step.Connecting(now.api, address, now.account)
                }
                ServerAddEvent.BackPressed -> when (val back = if (addingTo != null) null else step.back()) {
                    null -> {
                        leaving = true
                        navigator.back()
                    }
                    else -> step = back
                }
                ServerAddEvent.SettingsClicked -> navigator.push(Settings)
            }
        }

        return Screen(ServerAddState(background, step.panel(found)), eventSink)
    }
}
