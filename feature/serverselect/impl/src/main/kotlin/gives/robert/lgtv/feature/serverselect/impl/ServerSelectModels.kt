package gives.robert.lgtv.feature.serverselect.impl

import androidx.compose.ui.graphics.Color
import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.LoadingMessage

/**
 * The screen shows [panel] once the saved servers are read, [loadingMessage] until then.
 * [onBack]: Back (users → servers → leave); [onSettings]: the bar's Settings.
 */
data class ServerSelectState(
    val loadingMessage: LoadingMessage? = null,
    val panel: SelectMediaLibPanel? = null,
    val onBack: () -> Unit = {},
    val onSettings: () -> Unit = {},
) : UiState

/** A saved server as the screen shows it: no more than it draws. [baseUrl] is its id; [kind] colours the background. */
data class DisplayServer(
    val baseUrl: String,
    val name: String,
    val kind: ServerKind,
)

/**
 * A saved user as the screen shows it: no token, nothing it doesn't draw. [fallbackColor] fills
 * the avatar when [imageUrl] is null or fails to load; the same user always gets the same colour.
 */
data class DisplayUser(
    val userId: String,
    val userName: String,
    val imageUrl: String?,
    val fallbackColor: Color,
)

/**
 * What the screen shows, with the callbacks for its actions. The presenter makes each callback
 * once, so panels with the same data stay equal and Compose can skip them.
 *
 * Paths: pick a server → its users → pick a user (signs in, opens Main). Add server and Add user
 * open ServerAdd; Back (or Switch server) on the users goes back to the servers.
 */
sealed interface SelectMediaLibPanel {
    /** The saved servers; empty means none yet (the screen leads with Add server). */
    data class SelectingServer(
        val servers: List<DisplayServer>,
        val onAddServerClick: () -> Unit,
        val onSelectServerClick: (DisplayServer) -> Unit,
    ) : SelectMediaLibPanel

    /** [selectedServer]'s saved users; empty means none yet (the screen leads with Add user). */
    data class SelectingUser(
        val selectedServer: DisplayServer,
        val users: List<DisplayUser>,
        val onAddUserClick: (DisplayServer) -> Unit,
        val onSelectUserClick: (DisplayServer, DisplayUser) -> Unit,
        val onSwitchServerClick: () -> Unit,
    ) : SelectMediaLibPanel
}

/** Events carry ids; the presenter looks up the saved server or user. */
sealed interface ServerSelectEvent : UiEvent {
    data object AddServerClicked : ServerSelectEvent
    data class SelectServerClicked(val baseUrl: String) : ServerSelectEvent
    data class AddUserClicked(val baseUrl: String) : ServerSelectEvent
    data class SelectUserClicked(val baseUrl: String, val userId: String) : ServerSelectEvent
    /** Switch server, or Back on the users: back to the server list. Back on the list leaves. */
    data object BackPressed : ServerSelectEvent
    data object SettingsClicked : ServerSelectEvent
}
