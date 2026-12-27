import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The servers to pick from: those that answered, or the Plex account's. `onEnterAddress` to type one instead.
@Composable
func ServersFoundPanel(kind: ServerKind, servers: [DiscoveredServer], hazeState: HazeState,
                       onServerPicked: @escaping (DiscoveredServer) -> Void, onEnterAddress: @escaping () -> Void) {
    let first = remember { FocusRequester() }
    let color = onBackgroundColor()
    // Once, as the panel appears: servers arriving later must not take focus back.
    InitialFocus(first)
    Column(Modifier.empty.fillMaxWidth(), spacing: 12, horizontalAlignment: .center) {
        BasicText("\(serverLabel(kind)) servers found", style: LocalAppTypography.current.titleLarge.copy(color: color))
        for (index, server) in servers.enumerated() {
            key(server.id) {
                ServerRow(server: server, hazeState: hazeState, onClick: { onServerPicked(server) },
                          modifier: index == 0 ? Modifier.empty.focusRequester(first) : .empty)
            }
        }
        HourGlassButton("Enter an address", hazeState: hazeState, onClick: onEnterAddress, modifier: panelButton())
    }
}

/// A found server: its name, and its address under it.
@Composable
private func ServerRow(server: DiscoveredServer, hazeState: HazeState, onClick: @escaping () -> Void, modifier: Modifier) {
    let ink = LocalGlassColors.current.onGlass
    let typography = LocalAppTypography.current
    HourGlassCard(hazeState: hazeState, modifier: modifier.fillMaxWidth(), spacing: 4, contentPadding: 16, shape: .rounded(12),
                  onClick: onClick) {
        BasicText(server.name, style: typography.titleMedium.copy(color: ink), overflow: .ellipsis, maxLines: 1)
        if !server.address.isEmpty {
            BasicText(server.address, style: typography.bodySmall.copy(color: ink), overflow: .ellipsis, maxLines: 1)
        }
    }
}
