package gives.robert.lgtv.feature.serverselect.impl

import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.tooling.preview.Preview
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.TvPreviewSurface

private val den = DisplayServer("http://192.168.0.20:8096", "Den", ServerKind.JELLYFIN)
private val attic = DisplayServer("https://attic.plex.direct:32400", "Attic", ServerKind.PLEX)

@Preview(name = "ServerSelect - servers", widthDp = 960, heightDp = 540)
@Composable
internal fun ServerSelectServersPreview() {
    Preview(SelectMediaLibPanel.SelectingServer(listOf(den, attic), onAddServerClick = {}, onSelectServerClick = {}))
}

@Preview(name = "ServerSelect - no servers", widthDp = 960, heightDp = 540)
@Composable
internal fun ServerSelectEmptyPreview() {
    Preview(SelectMediaLibPanel.SelectingServer(emptyList(), onAddServerClick = {}, onSelectServerClick = {}))
}

@Preview(name = "ServerSelect - users", widthDp = 960, heightDp = 540)
@Composable
internal fun ServerSelectUsersPreview() {
    Preview(
        SelectMediaLibPanel.SelectingUser(
            selectedServer = attic,
            users = listOf(
                DisplayUser("1", "Rob", imageUrl = null, fallbackColor = Color(0xFF5B4B8A)),
                DisplayUser("2", "Sam", imageUrl = null, fallbackColor = Color(0xFF2F6F7E)),
            ),
            onAddUserClick = {},
            onSelectUserClick = { _, _ -> },
            onSwitchServerClick = {},
        ),
    )
}

@Preview(name = "ServerSelect - no users", widthDp = 960, heightDp = 540)
@Composable
internal fun ServerSelectNoUsersPreview() {
    Preview(SelectMediaLibPanel.SelectingUser(den, emptyList(), onAddUserClick = {}, onSelectUserClick = { _, _ -> }, onSwitchServerClick = {}))
}

@Composable
private fun Preview(panel: SelectMediaLibPanel) {
    TvPreviewSurface { ServerSelectScreen(state = ServerSelectState(panel = panel)) }
}
