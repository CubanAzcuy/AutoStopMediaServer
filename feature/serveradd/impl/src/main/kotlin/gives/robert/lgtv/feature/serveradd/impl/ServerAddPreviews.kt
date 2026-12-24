package gives.robert.lgtv.feature.serveradd.impl

import androidx.compose.runtime.Composable
import androidx.compose.ui.tooling.preview.Preview
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.sdk.api.server.DiscoveredServer
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.TvPreviewSurface

@Preview(name = "ServerAddPreview", widthDp = 960, heightDp = 540)
@Composable
internal fun ServerAddPreview() {
    TvPreviewSurface {
        ServerAddScreen(screen = Screen(ServerAddState()))
    }
}

@Preview(name = "ServerAdd, Plex focused", widthDp = 960, heightDp = 540)
@Composable
internal fun ServerAddPlexPreview() {
    TvPreviewSurface {
        ServerAddScreen(screen = Screen(ServerAddState(background = ServerKind.PLEX)))
    }
}

@Preview(name = "ServerAdd, servers found", widthDp = 960, heightDp = 540)
@Composable
internal fun ServerAddFoundPreview() {
    TvPreviewSurface {
        ServerAddScreen(
            screen = Screen(ServerAddState(
                panel = ServerAddPanel.ServersFound(
                    ServerKind.JELLYFIN,
                    listOf(DiscoveredServer("1", "Den", "http://192.168.0.20:8096")),
                ),
            )),
        )
    }
}

@Preview(name = "ServerAdd, address with error", widthDp = 960, heightDp = 540)
@Composable
internal fun ServerAddAddressPreview() {
    TvPreviewSurface {
        ServerAddScreen(
            screen = Screen(ServerAddState(
                background = ServerKind.PLEX,
                panel = ServerAddPanel.EnterAddress(ServerKind.PLEX, "http://192.168.0.5", "Couldn't reach http://192.168.0.5"),
            )),
        )
    }
}

@Preview(name = "ServerAdd, sign-in code", widthDp = 960, heightDp = 540)
@Composable
internal fun ServerAddCodePreview() {
    TvPreviewSurface {
        ServerAddScreen(
            screen = Screen(ServerAddState(panel = ServerAddPanel.SignInCode(ServerKind.JELLYFIN, "Den", "123456".toList()))),
        )
    }
}
