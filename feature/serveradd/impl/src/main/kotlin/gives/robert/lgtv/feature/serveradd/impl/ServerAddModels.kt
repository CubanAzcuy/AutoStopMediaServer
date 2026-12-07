package gives.robert.lgtv.feature.serveradd.impl

import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.sdk.api.server.DiscoveredServer
import gives.robert.lgtv.sdk.api.server.ServerKind

/**
 * The add-server screen. The background, illustration and top bar stay; only [panel] changes.
 * [background]: the server type focused or picked; the screen colours itself to match.
 */
data class ServerAddState(
    val background: ServerKind = ServerKind.JELLYFIN,
    val panel: ServerAddPanel = ServerAddPanel.ChooseType,
    val actions: ServerAddActions = ServerAddActions(),
) : UiState

/** What the screen's controls do, as callbacks the presenter made once. Each panel uses its own. */
data class ServerAddActions(
    /** OK on a server type; focus on one ([onTypeHovered]) recolours the background. */
    val onTypePicked: (ServerKind) -> Unit = {},
    val onTypeHovered: (ServerKind) -> Unit = {},
    /** OK on a server found on the network; [onEnterAddress] types one instead. */
    val onServerPicked: (DiscoveredServer) -> Unit = {},
    val onEnterAddress: () -> Unit = {},
    val onAddressChanged: (String) -> Unit = {},
    val onConnect: () -> Unit = {},
    /** BACK: one panel back, or leave the screen from [ServerAddPanel.ChooseType]. */
    val onBack: () -> Unit = {},
    val onSettings: () -> Unit = {},
)

/** What the right-hand panel shows. Each step after [ChooseType] knows which [kind] it's adding. */
sealed interface ServerAddPanel {
    /** Jellyfin or Plex. */
    data object ChooseType : ServerAddPanel

    /** Looking for servers on the network, with the departure board. */
    data class Searching(val kind: ServerKind, val loadingLines: List<String>, val destinationName: String) : ServerAddPanel

    /** Servers that answered. More can arrive while this shows. */
    data class ServersFound(val kind: ServerKind, val servers: List<DiscoveredServer>) : ServerAddPanel

    /** Typing an address. [error] is why the last try failed, if it did. */
    data class EnterAddress(val kind: ServerKind, val address: String, val error: String? = null) : ServerAddPanel

    /** Checking the address and starting sign-in. */
    data class Connecting(val kind: ServerKind, val address: String) : ServerAddPanel

    /**
     * Showing the code to approve: Quick Connect for Jellyfin, plex.tv/link for Plex.
     * [code] is one character per box/tile, in order (e.g. ['1','2','3','4','5','6']).
     * [url] is the page where it's entered (for a QR code), or null if there isn't one.
     */
    data class SignInCode(
        val kind: ServerKind,
        val serverName: String,
        val code: List<Char>,
        val url: String? = null,
        val error: String? = null,
    ) : ServerAddPanel
}

sealed interface ServerAddEvent : UiEvent {
    /** OK on a server type. */
    data class TypePicked(val kind: ServerKind) : ServerAddEvent

    /** A server type button got focus. */
    data class TypeHovered(val kind: ServerKind) : ServerAddEvent

    /** OK on a server found on the network. */
    data class ServerPicked(val server: DiscoveredServer) : ServerAddEvent

    /** "Enter an address" instead of picking a found server. */
    data object EnterAddressClicked : ServerAddEvent

    data class AddressChanged(val value: String) : ServerAddEvent

    data object ConnectClicked : ServerAddEvent

    /** BACK: one panel back, or leave the screen from [ServerAddPanel.ChooseType]. */
    data object BackPressed : ServerAddEvent

    data object SettingsClicked : ServerAddEvent
}
