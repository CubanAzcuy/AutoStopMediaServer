import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let tickSize: CGFloat = 24
private let black = Color(0xFF00_0000)
private let white = Color(0xFFFF_FFFF)

/// The servers to pick one from: those that answered, on one glass card. `onEnterAddress` to type
/// one instead.
@Composable
func ServersFoundPanel(
    kind: ServerKind,
    servers: [DiscoveredServer],
    hazeState: HazeState,
    onServerPicked: @escaping (DiscoveredServer) -> Void,
    onEnterAddress: @escaping () -> Void,
) {
    let first = remember { FocusRequester() }
    let ink = LocalGlassColors.current.onGlass
    // Once, as the panel appears: servers arriving later must not take focus back.
    InitialFocus(first)
    HourGlassCard(
        hazeState: hazeState,
        modifier: Modifier.empty.fillMaxWidth(),
        horizontalAlignment: .center,
        spacing: 16,
    ) {
        BasicText(
            "\(serverLabel(kind)) servers found",
            style: LocalAppTypography.current.titleLarge.copy(color: ink),
        )
        ServerRows(servers, first: first, onServerPicked: onServerPicked)
        HourGlassButton(
            "Enter an address",
            hazeState: hazeState,
            onClick: onEnterAddress,
            modifier: panelButton(),
        )
    }
}

/// The found servers, the first of them taking `first`.
@Composable
private func ServerRows(
    _ servers: [DiscoveredServer],
    first: FocusRequester,
    onServerPicked: @escaping (DiscoveredServer) -> Void,
) {
    Column(Modifier.empty.fillMaxWidth(), spacing: 8) {
        for (index, server) in servers.enumerated() {
            key(server.id) {
                ServerRow(
                    server: server,
                    onClick: { onServerPicked(server) },
                    modifier: index == 0 ? Modifier.empty.focusRequester(first) : .empty,
                )
            }
        }
    }
}

/// The Plex account's servers, any number of them to connect: each row ticks on and off, and the
/// button under them connects the ticked ones.
@Composable
func AccountServersPanel(
    kind: ServerKind,
    servers: [DiscoveredServer],
    ticked: Set<String>,
    error: String?,
    hazeState: HazeState,
    onServerToggled: @escaping (DiscoveredServer) -> Void,
    onConnect: @escaping () -> Void,
    onEnterAddress: @escaping () -> Void,
) {
    let first = remember { FocusRequester() }
    let ink = LocalGlassColors.current.onGlass
    let count = ticked.count
    InitialFocus(first)
    HourGlassCard(
        hazeState: hazeState,
        modifier: Modifier.empty.fillMaxWidth(),
        horizontalAlignment: .center,
        spacing: 16,
    ) {
        BasicText(
            "\(serverLabel(kind)) servers found",
            style: LocalAppTypography.current.titleLarge.copy(color: ink),
        )
        if let error { PanelMessage(error) }
        TickedRows(servers, ticked: ticked, first: first, onServerToggled: onServerToggled)
        HourGlassButton(
            count == 1 ? "Connect 1 server" : "Connect \(count) servers",
            hazeState: hazeState,
            onClick: onConnect,
            modifier: panelButton(),
            enabled: count > 0,
        )
        HourGlassButton(
            "Enter an address",
            hazeState: hazeState,
            onClick: onEnterAddress,
            modifier: panelButton(),
        )
    }
}

/// The account's servers, the first of them taking `first`.
@Composable
private func TickedRows(
    _ servers: [DiscoveredServer],
    ticked: Set<String>,
    first: FocusRequester,
    onServerToggled: @escaping (DiscoveredServer) -> Void,
) {
    Column(Modifier.empty.fillMaxWidth(), spacing: 8) {
        for (index, server) in servers.enumerated() {
            key(server.id) {
                TickedServerRow(
                    server: server,
                    ticked: ticked.contains(server.id),
                    onClick: { onServerToggled(server) },
                    modifier: index == 0 ? Modifier.empty.focusRequester(first) : .empty,
                )
            }
        }
    }
}

/// One of the account's servers: its tick, then its name and address. White with black ink when
/// focused.
@Composable
private func TickedServerRow(
    server: DiscoveredServer,
    ticked: Bool,
    onClick: @escaping () -> Void,
    modifier: Modifier = .empty,
) {
    HourGlassRow(onClick: onClick, modifier: modifier.fillMaxWidth()) { ink in
        Row(Modifier.empty.fillMaxWidth(), spacing: 14, verticalAlignment: .center) {
            Tick(ticked: ticked, ink: ink)
            Column(Modifier.empty.weight(1), spacing: 4) {
                ServerWords(server: server, ink: ink)
            }
        }
    }
}

/// An empty ring when off; a filled one with a check when on.
@Composable
private func Tick(ticked: Bool, ink: Color) {
    // The check is in the colour the ink is not: white on a lit row's black.
    let mark = ink == black || !LocalGlassColors.current.isDark ? white : black
    Canvas(Modifier.empty.size(tickSize)) { scope in
        let width = scope.size.width
        let height = scope.size.height
        if ticked {
            scope.drawCircle(ink, radius: width / 2, center: scope.center)
            scope.drawLine(
                mark,
                start: CGPoint(x: width * 0.28, y: height * 0.52),
                end: CGPoint(x: width * 0.44, y: height * 0.68),
                strokeWidth: width * 0.1,
                cap: .round,
            )
            scope.drawLine(
                mark,
                start: CGPoint(x: width * 0.44, y: height * 0.68),
                end: CGPoint(x: width * 0.74, y: height * 0.34),
                strokeWidth: width * 0.1,
                cap: .round,
            )
        } else {
            scope.drawCircle(
                ink.copy(alpha: 0.6),
                radius: width / 2 - 1,
                center: scope.center,
                style: .stroke(width: 2),
            )
        }
    }
}

/// A server's name, and its address under it.
@Composable
private func ServerWords(server: DiscoveredServer, ink: Color) {
    let typography = LocalAppTypography.current
    BasicText(
        server.name,
        style: typography.titleMedium.copy(color: ink),
        overflow: .ellipsis,
        maxLines: 1,
    )
    if !server.address.isEmpty {
        BasicText(
            server.address,
            style: typography.bodySmall.copy(color: ink),
            overflow: .ellipsis,
            maxLines: 1,
        )
    }
}

/// A found server: its name, and its address under it. White with black ink when focused.
@Composable
private func ServerRow(
    server: DiscoveredServer,
    onClick: @escaping () -> Void,
    modifier: Modifier = .empty,
) {
    HourGlassRow(onClick: onClick, modifier: modifier.fillMaxWidth()) { ink in
        Column(Modifier.empty.fillMaxWidth(), spacing: 4) {
            ServerWords(server: server, ink: ink)
        }
    }
}
