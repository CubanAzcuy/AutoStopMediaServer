package gives.robert.lgtv.feature.accounts.impl.accounts

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Lock
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.tv.material3.ClickableSurfaceDefaults
import androidx.tv.material3.Icon
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Surface
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.R
import gives.robert.lgtv.ui.RemoteImage
import gives.robert.lgtv.ui.Scaffold
import gives.robert.lgtv.ui.ScreenHeader
import gives.robert.lgtv.ui.ScreenLoading
import gives.robert.lgtv.ui.TopAppBar
import gives.robert.lgtv.ui.glass.GeometricBackground
import gives.robert.lgtv.ui.glass.GlassCard
import gives.robert.lgtv.ui.glass.GlassSheet
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.glass.PinSheet
import gives.robert.lgtv.ui.glass.palette
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.ui.playback.ChoiceLine
import gives.robert.lgtv.ui.requestWhenReady
import kotlin.time.Duration.Companion.minutes

private val RowWidth = 460.dp
private val RowShape = RoundedCornerShape(16.dp)
private val AvatarSize = 28.dp
private val ServerIconSize = 20.dp
private val IconGap = 10.dp

/**
 * Presentational only (a [Screen] in: its state to draw, its sink for events): every saved account as a row, the one in use first
 * focused (else the first), then Add server. BACK is [AccountsEvent.BackPressed].
 */
@Composable
fun AccountsScreen(screen: Screen<AccountsState, AccountsEvent>) {
    val state = screen.state
    BackHandler { screen.eventSink(AccountsEvent.BackPressed) }
    val loading = state.loadingMessage
    GeometricBackground(palette = ServerKind.JELLYFIN.palette()) { hazeState ->
        Scaffold(topBar = { TopAppBar() }) { padding ->
            Box(Modifier.fillMaxSize().padding(padding)) {
                when {
                    loading != null -> ScreenLoading(loading, hazeState)
                    else -> AccountList(state, screen.eventSink, hazeState)
                }
            }
        }
    }
    state.pinPrompt?.let { prompt -> PinSheet(prompt.title, prompt.message, onEntered = { pin -> screen.eventSink(AccountsEvent.PinEntered(pin)) }, onDismiss = { screen.eventSink(AccountsEvent.PinCancelled) }) }
    state.timePicker?.let { picker -> TimeSheet(picker, screen.eventSink) }
}

/** How long a timed sub account may watch: one line per length, the first focused. */
@Composable
private fun TimeSheet(picker: TimePicker, eventSink: (AccountsEvent) -> Unit) {
    GlassSheet(onDismiss = { eventSink(AccountsEvent.PinCancelled) }) {
        val first = remember { FocusRequester() }
        Text(picker.title, style = MaterialTheme.typography.headlineSmall, color = LocalGlassColors.current.onGlass)
        Spacer(Modifier.height(16.dp))
        LazyColumn(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            itemsIndexed(picker.options, key = { _, option -> option.minutes }, contentType = { _, _ -> "time" }) { index, option ->
                ChoiceLine(
                    name = null,
                    value = option.label,
                    detail = null,
                    onClick = { eventSink(AccountsEvent.TimePicked(option.minutes)) },
                    picked = false,
                    modifier = if (index == 0) Modifier.focusRequester(first) else Modifier,
                )
            }
        }
        // A lazy item: it isn't there until the list has laid out.
        LaunchedEffect(picker.title) { first.requestWhenReady() }
    }
}

/** The header, then the rows on a glass card, scrolling when there are many. */
@Composable
private fun AccountList(state: AccountsState, eventSink: (AccountsEvent) -> Unit, hazeState: HazeState) {
    val focused = remember { FocusRequester() }
    val focusIndex = state.rows.indexOfFirst { row -> row.signedIn }.takeIf { it >= 0 } ?: 0
    SideEffect(state.rows.size) { runCatching { focused.requestFocus() } }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(title = "Accounts", hint = state.notice ?: if (state.rows.isEmpty()) "No servers yet. Add your Jellyfin or Plex server to start." else null)
        GlassCard(
            hazeState = hazeState,
            modifier = Modifier.padding(start = 96.dp, top = 24.dp, bottom = 24.dp).width(RowWidth + 56.dp),
            spacing = 10.dp,
        ) {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                state.rows.forEachIndexed { index, row ->
                    AccountRowItem(
                        row,
                        onClick = { eventSink(AccountsEvent.AccountClicked(row.baseUrl, row.user?.userId, row.subAccount?.id)) },
                        modifier = if (index == focusIndex) Modifier.focusRequester(focused) else Modifier,
                    )
                }
                AddServerRow(
                    onClick = { eventSink(AccountsEvent.AddServerClicked) },
                    modifier = if (state.rows.isEmpty()) Modifier.focusRequester(focused) else Modifier,
                )
            }
        }
    }
}

/** A focusable row: white with black text when focused, faint glass otherwise. */
@Composable
private fun RowSurface(onClick: () -> Unit, modifier: Modifier, content: @Composable (Color) -> Unit) {
    Surface(
        onClick = onClick,
        modifier = modifier.width(RowWidth),
        shape = ClickableSurfaceDefaults.shape(RowShape),
        scale = ClickableSurfaceDefaults.scale(focusedScale = 1.03f),
        colors = ClickableSurfaceDefaults.colors(
            containerColor = Color.White.copy(alpha = 0.08f),
            contentColor = Color.White,
            focusedContainerColor = Color.White,
            focusedContentColor = Color.Black,
        ),
    ) {
        Box(Modifier.padding(horizontal = 18.dp, vertical = 12.dp)) { content(androidx.tv.material3.LocalContentColor.current) }
    }
}

/** Line one: the server's type icon and name. Line two: the user's picture and name (or "Sign in"). */
@Composable
private fun AccountRowItem(row: AccountRow, onClick: () -> Unit, modifier: Modifier) {
    RowSurface(onClick, modifier) { ink ->
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(IconGap), verticalAlignment = Alignment.CenterVertically) {
                Image(painterResource(row.kind.icon()), contentDescription = row.kind.name, modifier = Modifier.size(ServerIconSize))
                Text(row.serverName, style = MaterialTheme.typography.titleMedium, color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                if (row.signedIn) Text("Signed in", style = MaterialTheme.typography.labelMedium, color = ink.copy(alpha = 0.7f))
                if (row.locked) Icon(Icons.Default.Lock, contentDescription = "PIN", tint = ink.copy(alpha = 0.7f), modifier = Modifier.size(16.dp))
            }
            // Under the server's name: the picture starts where the name does.
            Row(
                Modifier.padding(start = ServerIconSize + IconGap),
                horizontalArrangement = Arrangement.spacedBy(IconGap),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                val user = row.user
                val subAccount = row.subAccount
                if (user != null && subAccount != null) {
                    UserPicture(user.copy(name = subAccount.name, imageUrl = null))
                    Text(subAccount.name, style = MaterialTheme.typography.bodyLarge, color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(subAccount.ageLabel, style = MaterialTheme.typography.labelMedium, color = ink.copy(alpha = 0.7f))
                } else if (user != null) {
                    UserPicture(user)
                    Text(user.name, style = MaterialTheme.typography.bodyLarge, color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                } else {
                    Icon(Icons.Default.Add, contentDescription = null, tint = ink, modifier = Modifier.size(AvatarSize))
                    Text("Sign in", style = MaterialTheme.typography.bodyLarge, color = ink)
                }
            }
        }
    }
}

/** The last row: Add server (the setup flow). */
@Composable
private fun AddServerRow(onClick: () -> Unit, modifier: Modifier) {
    RowSurface(onClick, modifier) { ink ->
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Default.Add, contentDescription = null, tint = ink, modifier = Modifier.size(24.dp))
            Text("Add server", style = MaterialTheme.typography.titleMedium, color = ink)
        }
    }
}

/** The user's picture in a small circle, or their initial on their colour. */
@Composable
private fun UserPicture(user: AccountUser) {
    Box(Modifier.size(AvatarSize).clip(CircleShape)) {
        RemoteImage(
            url = user.imageUrl,
            contentDescription = null,
            modifier = Modifier.fillMaxSize(),
            placeholder = {
                Box(Modifier.fillMaxSize().background(user.fallbackColor), contentAlignment = Alignment.Center) {
                    Text(user.name.firstOrNull()?.uppercase() ?: "?", style = MaterialTheme.typography.labelLarge, color = Color.White)
                }
            },
        )
    }
}

private fun ServerKind.icon(): Int = when (this) {
    ServerKind.JELLYFIN -> R.drawable.ic_jellyfin
    ServerKind.PLEX -> R.drawable.ic_plex
}
