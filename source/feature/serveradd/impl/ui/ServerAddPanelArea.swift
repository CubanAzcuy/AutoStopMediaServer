import CorePresenter
import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// What Jellyfin's two ways in, or Back, takes of the panel's height with the space beside it.
private let panelExtraHeight: CGFloat = 68
private let toggleLabels: [(method: SignInMethod, label: String)] = [
    (.password, "Password"), (.quickConnect, "Quick Connect"),
]

/// Set where the window is so low that the code panel has to be small.
let LocalShortWindow = compositionLocalOf { false }

/// Jellyfin's choice of how to sign in, the panel for this step (cross-fading between steps), and
/// with a remote, Back (elsewhere it is the screen's `BackBar`).
@Composable
func PanelArea(
    panel: ServerAddPanel,
    height: CGFloat?,
    hazeState: HazeState,
    events: EventSink<ServerAddEvent>,
) {
    let television = LocalDeviceKind.current == .tv
    // Where the height is given, every step's panel takes all of it: the searching board sits at
    // the bottom, the others in the middle.
    let back = television && showsBack(panel, television: television)
    let extras = (signInMethod(panel) != nil ? panelExtraHeight : 0) + (back ? panelExtraHeight : 0)
    let panelHeight = max((height ?? 0) - extras, 0)
    Column(
        Modifier.empty.fillMaxWidth(),
        spacing: LocalShortWindow.current ? 10 : 20,
        horizontalAlignment: .center,
    ) {
        if let method = signInMethod(panel) {
            MethodToggle(method, hazeState: hazeState, events: events)
        }
        AnimatedContent(
            panel,
            modifier: Modifier.empty.fillMaxWidth(),
            transitionSpec: { scope in
                panelTransition(from: scope.initialState, to: scope.targetState)
            },
            contentAlignment: .topCenter,
            // Typing or a new server found updates the panel in place; only a new step animates.
            contentKey: { panelName($0) },
        ) { _, shown in
            Box(
                Modifier.empty.fillMaxWidth().heightIn(min: panelHeight),
                contentAlignment: isSearching(shown) ? .bottomCenter : .center,
            ) {
                PanelFor(panel: shown, hazeState: hazeState, events: events)
            }
        }
        if back {
            BackButton(
                hazeState: hazeState,
                takesFocus: television,
                onClick: { events(.backPressed) },
            )
        }
    }
}

/// The panel for this step, given just the callbacks it uses.
@Composable
private func PanelFor(
    panel: ServerAddPanel,
    hazeState: HazeState,
    events: EventSink<ServerAddEvent>,
) {
    switch panel {
        case .chooseType:
            ChooseTypePanel(
                hazeState: hazeState,
                onPicked: { events(.typePicked($0)) },
                onHovered: { events(.typeHovered($0)) },
            )
        case .searching(_, let message):
            SearchingPanel(message: message, hazeState: hazeState)
        case .serversFound(let kind, let servers):
            ServersFoundPanel(
                kind: kind,
                servers: servers,
                hazeState: hazeState,
                onServerPicked: { events(.serverPicked($0)) },
                onEnterAddress: { events(.enterAddressClicked) },
            )
        case .accountServers(let kind, let servers, let ticked, let error):
            AccountServersPanel(
                kind: kind,
                servers: servers,
                ticked: ticked,
                error: error,
                hazeState: hazeState,
                onServerToggled: { events(.serverToggled($0)) },
                onConnect: { events(.connectSelectedClicked) },
                onEnterAddress: { events(.enterAddressClicked) },
            )
        default: SignInPanelFor(panel: panel, hazeState: hazeState, events: events)
    }
}

/// The steps once there is an address: connecting, then signing in.
@Composable
private func SignInPanelFor(
    panel: ServerAddPanel,
    hazeState: HazeState,
    events: EventSink<ServerAddEvent>,
) {
    switch panel {
        case .enterAddress(_, let address, let error):
            EnterAddressPanel(
                address: address,
                error: error,
                hazeState: hazeState,
                onAddressChanged: { events(.addressChanged($0)) },
                onConnect: { events(.connectClicked) },
            )
        case .connecting(_, let name):
            ConnectingPanel(name: name, hazeState: hazeState)
        case .connectedPartly(_, let name, let notice):
            ConnectingPanel(name: name, hazeState: hazeState, notice: notice)
        case .signInCode(let code):
            SignInCodePanel(
                panel: code,
                hazeState: hazeState,
                onNewCode: { events(.newCodeClicked) },
            )
        case .signInPassword(let form):
            SignInPasswordPanel(
                panel: form,
                hazeState: hazeState,
                onNameChanged: { events(.nameChanged($0)) },
                onPasswordChanged: { events(.passwordChanged($0)) },
                onSignIn: { events(.signInClicked) },
            )
        default: break  // the steps before, drawn above
    }
}

/// Outside the cross-fade, so it keeps the focus while the panel under it changes. With a remote
/// the code panel has nothing else to hold it.
@Composable
private func MethodToggle(
    _ method: SignInMethod,
    hazeState: HazeState,
    events: EventSink<ServerAddEvent>,
) {
    ToggleGroup(
        toggleLabels.enumerated()
            .map {
                Toggle(
                    label: $0.element.label,
                    key: $0.offset,
                    selected: $0.element.method == method,
                )
            },
        hazeState: hazeState,
        onClick: { toggle in events(.methodPicked(toggleLabels[toggle.key].method)) },
        requestInitialFocus: LocalDeviceKind.current == .tv && method == .quickConnect,
    )
}

@Composable
private func BackButton(hazeState: HazeState, takesFocus: Bool, onClick: @escaping () -> Void) {
    let focus = remember { FocusRequester() }
    LaunchedEffect(takesFocus) { _ in
        if takesFocus { _ = await focus.requestWhenReady() }
    }
    let modifier = panelButton().focusRequester(focus)
    PlatformButton("Back", onClick: onClick, modifier: modifier, prominent: false) {
        HourGlassButton("Back", hazeState: hazeState, onClick: onClick, modifier: modifier)
    }
}
