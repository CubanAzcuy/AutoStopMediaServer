package gives.robert.lgtv.feature.serverselect.impl

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Border
import androidx.tv.material3.ClickableSurfaceDefaults
import androidx.tv.material3.Icon
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Surface
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.serverselect.impl.SelectMediaLibPanel.SelectingServer
import gives.robert.lgtv.feature.serverselect.impl.SelectMediaLibPanel.SelectingUser
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.RemoteImage
import gives.robert.lgtv.ui.Scaffold
import gives.robert.lgtv.ui.ScreenHeader
import gives.robert.lgtv.ui.ScreenLoading
import gives.robert.lgtv.ui.SettingsAction
import gives.robert.lgtv.ui.TopAppBar
import gives.robert.lgtv.ui.glass.GeometricBackground
import gives.robert.lgtv.ui.glass.GlassButton
import gives.robert.lgtv.ui.glass.GlassCard
import gives.robert.lgtv.ui.glass.palette

/**
 * Presentational only (a [Screen] in: its state to draw, its sink for events): the saved servers, then a server's users. The
 * background takes the selected server's colours.
 */
@Composable
fun ServerSelectScreen(screen: Screen<ServerSelectState, ServerSelectEvent>) {
    val state = screen.state
    val panel = state.panel
    val loading = state.loadingMessage
    val kind = (panel as? SelectingUser)?.selectedServer?.kind ?: ServerKind.JELLYFIN
    BackHandler { screen.eventSink(ServerSelectEvent.BackPressed) }

    GeometricBackground(palette = kind.palette()) { hazeState ->
        Scaffold(topBar = { TopAppBar(actions = { SettingsAction(hazeState, onClick = { screen.eventSink(ServerSelectEvent.SettingsClicked) }) }) }) { padding ->
            Box(Modifier.fillMaxSize().padding(padding)) {
                when {
                    panel != null -> PanelContent(panel, screen.eventSink, hazeState)
                    loading != null -> ScreenLoading(loading, hazeState)
                }
            }
        }
    }
}

/** The panel for the step: the server list or a server's users. */
@Composable
private fun PanelContent(panel: SelectMediaLibPanel, eventSink: (ServerSelectEvent) -> Unit, hazeState: HazeState) {
    when (panel) {
        is SelectingServer -> ServerPanel(panel, eventSink, hazeState)
        is SelectingUser -> UserPanel(panel, eventSink, hazeState)
    }
}

/** The saved servers as glass buttons, then Add server. With none saved, Add server leads. */
@Composable
private fun ServerPanel(panel: SelectingServer, eventSink: (ServerSelectEvent) -> Unit, hazeState: HazeState) {
    val first = remember { FocusRequester() }
    SideEffect(panel.servers.isEmpty()) { runCatching { first.requestFocus() } }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(
            title = "Choose a server",
            hint = if (panel.servers.isEmpty()) "No servers yet. Add your Jellyfin or Plex server to start." else null,
        )
        GlassCard(
            hazeState = hazeState,
            modifier = Modifier.padding(start = 96.dp, top = 32.dp).width(420.dp),
            spacing = 12.dp,
        ) {
            panel.servers.forEachIndexed { index, server ->
                GlassButton(
                    label = server.name,
                    hazeState = hazeState,
                    onClick = { eventSink(ServerSelectEvent.SelectServerClicked(server.baseUrl)) },
                    modifier = Modifier.width(360.dp).then(if (index == 0) Modifier.focusRequester(first) else Modifier),
                    contentAlignment = Alignment.CenterStart,
                )
            }
            GlassButton(
                label = "Add server",
                hazeState = hazeState,
                onClick = { eventSink(ServerSelectEvent.AddServerClicked) },
                modifier = Modifier.width(360.dp).then(if (panel.servers.isEmpty()) Modifier.focusRequester(first) else Modifier),
                contentAlignment = Alignment.CenterStart,
            ) { PlusIcon() }
        }
    }
}

/** "Who's watching?": the server's users as avatars, then Add user; Switch server goes back to the list. */
@Composable
private fun UserPanel(panel: SelectingUser, eventSink: (ServerSelectEvent) -> Unit, hazeState: HazeState) {
    val first = remember { FocusRequester() }
    SideEffect(panel.selectedServer.baseUrl) { runCatching { first.requestFocus() } }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(
            title = "Who's watching?",
            hint = if (panel.users.isEmpty()) "No one on ${panel.selectedServer.name} yet. Add a user to sign in." else panel.selectedServer.name,
        )
        // A handful of users at most: a plain scrolling row, composed at once (so focus lands on the first frame).
        Row(
            modifier = Modifier
                .padding(top = 48.dp)
                .horizontalScroll(rememberScrollState())
                .padding(horizontal = 96.dp),
            horizontalArrangement = Arrangement.spacedBy(40.dp),
        ) {
            panel.users.forEachIndexed { index, user ->
                Avatar(
                    name = user.userName,
                    onClick = { eventSink(ServerSelectEvent.SelectUserClicked(panel.selectedServer.baseUrl, user.userId)) },
                    modifier = if (index == 0) Modifier.focusRequester(first) else Modifier,
                ) {
                    RemoteImage(
                        url = user.imageUrl,
                        contentDescription = null,
                        modifier = Modifier.fillMaxSize(),
                        // Shown while loading, and when there's no avatar or it fails: their colour and initial.
                        placeholder = { Initial(user.userName, user.fallbackColor) },
                    )
                }
            }
            Avatar(
                name = "Add user",
                onClick = { eventSink(ServerSelectEvent.AddUserClicked(panel.selectedServer.baseUrl)) },
                modifier = if (panel.users.isEmpty()) Modifier.focusRequester(first) else Modifier,
            ) {
                Box(Modifier.fillMaxSize().background(Color.White.copy(alpha = 0.12f)), contentAlignment = Alignment.Center) {
                    PlusIcon(size = 40.dp)
                }
            }
        }
        GlassButton(
            label = "Switch server",
            hazeState = hazeState,
            onClick = { eventSink(ServerSelectEvent.BackPressed) },
            modifier = Modifier.padding(start = 96.dp, top = 48.dp),
        )
    }
}

/** A round, focusable avatar that grows and gets a white ring when focused, with [name] under it. */
@Composable
private fun Avatar(
    name: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    picture: @Composable () -> Unit,
) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Surface(
            onClick = onClick,
            modifier = modifier.size(AvatarSize),
            shape = ClickableSurfaceDefaults.shape(shape = CircleShape),
            scale = ClickableSurfaceDefaults.scale(focusedScale = 1.1f),
            border = ClickableSurfaceDefaults.border(
                border = Border(BorderStroke(2.dp, Color.Black.copy(alpha = 0.5f)), shape = CircleShape),
                focusedBorder = Border(BorderStroke(4.dp, Color.White), shape = CircleShape),
            ),
            colors = ClickableSurfaceDefaults.colors(containerColor = Color.Transparent, focusedContainerColor = Color.Transparent),
        ) { picture() }
        Text(
            text = name,
            style = MaterialTheme.typography.titleMedium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.width(AvatarSize),
            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
        )
    }
}

/** The user's first letter on their colour: the avatar when they have no picture. */
@Composable
private fun Initial(name: String, color: Color) {
    Box(Modifier.fillMaxSize().background(color), contentAlignment = Alignment.Center) {
        Text(
            text = name.firstOrNull()?.uppercase() ?: "?",
            style = MaterialTheme.typography.displaySmall,
            color = Color.White,
        )
    }
}

@Composable
private fun PlusIcon(size: Dp = 24.dp) {
    Icon(imageVector = Icons.Default.Add, contentDescription = null, tint = Color.White, modifier = Modifier.size(size))
}

private val AvatarSize = 132.dp
