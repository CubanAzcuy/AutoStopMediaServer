import CorePresenter
import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The widest the panel gets in a tablet's or desktop's window.
private let panelWidth: CGFloat = 560
private let toggleLabels: [(method: SignInMethod, label: String)] = [(.password, "Name and password"), (.quickConnect, "Quick Connect")]

/// The background and title stay; only the panel for `ServerAddState.panel` changes (each lives in `panels/`). One drawing that adapts: two
/// halves on TV, one scrolling column in a narrow window, a centred panel in a wide one.
@Composable
func ServerAddScreen(_ screen: Screen<ServerAddState, ServerAddEvent>) {
    let state = screen.state
    let events = screen.eventSink
    let device = LocalDeviceKind.current
    // At the first step the system's back is left alone: it pops the screen, or leaves the app where this is the first one.
    let canStepBack = state.panel != .chooseType
    SideEffect { events(.shownOn(serverAddDevice(device))) }
    #if os(Android) || os(Linux) || os(iOS) || os(tvOS)
    BackHandler(enabled: canStepBack) { events(.backPressed) }
    #endif
    BackdropBackground(palette: state.background == .plex ? .plex : .purple) { hazeState in
        Box(Modifier.empty.fillMaxSize().onKeyEvent { event in
            guard canStepBack && event.type == .KeyDown && event.key == Key.Escape else { return false }
            events(.backPressed)
            return true
        }) {
            if device == .tv {
                TwoHalves(panel: state.panel, hazeState: hazeState, events: events)
            } else if LocalWindowClass.current == .compact {
                OneColumn(panel: state.panel, hazeState: hazeState, events: events)
            } else {
                CentredPanel(panel: state.panel, hazeState: hazeState, events: events)
            }
            if case .searching(_, let message) = state.panel { ScreenLoading(message, hazeState: hazeState) }
        }
    }
}

/// TV: the title on the left, the panel on the right.
@Composable
private func TwoHalves(panel: ServerAddPanel, hazeState: HazeState, events: EventSink<ServerAddEvent>) {
    let color = onBackgroundColor()
    let side = screenSidePadding()
    Row(Modifier.empty.fillMaxSize().padding(horizontal: side, vertical: 27), horizontalArrangement: .spacedBy(48),
        verticalAlignment: .center) {
        Box(Modifier.empty.weight(1), contentAlignment: .center) {
            BasicText(panelTitle(panel), style: LocalAppTypography.current.displaySmall.copy(color: color, textAlign: .center))
        }
        Box(Modifier.empty.weight(1).fillMaxHeight(), contentAlignment: .center) {
            Column(Modifier.empty.fillMaxWidth().verticalScroll(rememberScrollState()).padding(8), horizontalAlignment: .center) {
                PanelArea(panel: panel, hazeState: hazeState, events: events)
            }
        }
    }
}

/// A phone: the title, then the panel, scrolling, above the keyboard.
@Composable
private func OneColumn(panel: ServerAddPanel, hazeState: HazeState, events: EventSink<ServerAddEvent>) {
    let side = screenSidePadding()
    Column(Modifier.empty.fillMaxSize().safeDrawingPadding().imePadding().verticalScroll(rememberScrollState()), spacing: 24,
           horizontalAlignment: .center) {
        ScreenHeader(panelTitle(panel), modifier: Modifier.empty.fillMaxWidth())
        Column(Modifier.empty.fillMaxWidth().padding(start: side, end: side, bottom: 24), horizontalAlignment: .center) {
            PanelArea(panel: panel, hazeState: hazeState, events: events)
        }
    }
}

/// A tablet or a desktop window: the title and the panel in the middle.
@Composable
private func CentredPanel(panel: ServerAddPanel, hazeState: HazeState, events: EventSink<ServerAddEvent>) {
    let color = onBackgroundColor()
    Box(Modifier.empty.fillMaxSize().safeDrawingPadding().imePadding(), contentAlignment: .center) {
        Column(Modifier.empty.widthIn(max: panelWidth).fillMaxWidth().verticalScroll(rememberScrollState()).padding(24), spacing: 24,
               horizontalAlignment: .center) {
            BasicText(panelTitle(panel), style: LocalAppTypography.current.headlineMedium.copy(color: color, textAlign: .center))
            PanelArea(panel: panel, hazeState: hazeState, events: events)
        }
    }
}

/// Jellyfin's choice of how to sign in, the panel for this step (cross-fading between steps), and Back.
@Composable
private func PanelArea(panel: ServerAddPanel, hazeState: HazeState, events: EventSink<ServerAddEvent>) {
    let television = LocalDeviceKind.current == .tv
    Column(Modifier.empty.fillMaxWidth(), spacing: 20, horizontalAlignment: .center) {
        if let method = signInMethod(panel) {
            // Outside the cross-fade, so it keeps the focus while the panel under it changes. With a remote the code panel has nothing
            // else to hold it.
            ToggleGroup(toggleLabels.enumerated().map { Toggle(label: $0.element.label, key: $0.offset, selected: $0.element.method == method) },
                        hazeState: hazeState, onClick: { toggle in events(.methodPicked(toggleLabels[toggle.key].method)) },
                        requestInitialFocus: television && method == .quickConnect)
        }
        AnimatedContent(panel, modifier: Modifier.empty.fillMaxWidth(),
                        transitionSpec: { _ in fadeIn(animationSpec: .tween(durationMillis: 220))
                            .togetherWith(fadeOut(animationSpec: .tween(durationMillis: 120))) },
                        contentAlignment: .topCenter,
                        // Typing or a new server found updates the panel in place; only a new step animates.
                        contentKey: { panelName($0) }) { _, shown in
            Box(Modifier.empty.fillMaxWidth(), contentAlignment: .center) {
                PanelFor(panel: shown, hazeState: hazeState, events: events)
            }
        }
        if showsBack(panel, television: television) {
            BackButton(hazeState: hazeState, takesFocus: television, onClick: { events(.backPressed) })
        }
    }
}

/// The panel for this step, given just the callbacks it uses.
@Composable
private func PanelFor(panel: ServerAddPanel, hazeState: HazeState, events: EventSink<ServerAddEvent>) {
    switch panel {
    case .chooseType:
        ChooseTypePanel(hazeState: hazeState, onPicked: { events(.typePicked($0)) }, onHovered: { events(.typeHovered($0)) })
    case .searching:
        Box(Modifier.empty) {}
    case .serversFound(let kind, let servers):
        ServersFoundPanel(kind: kind, servers: servers, hazeState: hazeState, onServerPicked: { events(.serverPicked($0)) },
                          onEnterAddress: { events(.enterAddressClicked) })
    case .enterAddress(_, let address, let error):
        EnterAddressPanel(address: address, error: error, hazeState: hazeState, onAddressChanged: { events(.addressChanged($0)) },
                          onConnect: { events(.connectClicked) })
    case .connecting(_, let name):
        ConnectingPanel(name: name, hazeState: hazeState)
    case .signInCode(let code):
        SignInCodePanel(panel: code, hazeState: hazeState, onNewCode: { events(.newCodeClicked) })
    case .signInPassword(let form):
        SignInPasswordPanel(panel: form, hazeState: hazeState, onNameChanged: { events(.nameChanged($0)) },
                            onPasswordChanged: { events(.passwordChanged($0)) }, onSignIn: { events(.signInClicked) })
    }
}

@Composable
private func BackButton(hazeState: HazeState, takesFocus: Bool, onClick: @escaping () -> Void) {
    let focus = remember { FocusRequester() }
    LaunchedEffect(takesFocus) { _ in
        if takesFocus { _ = await focus.requestWhenReady() }
    }
    HourGlassButton("Back", hazeState: hazeState, onClick: onClick, modifier: Modifier.empty.focusRequester(focus))
}

private func serverAddDevice(_ device: DeviceKind) -> ServerAddDevice {
    switch device {
    case .tv: .tv
    case .phone: .phone
    case .desk: .desk
    }
}

/// On TV the remote's Back does it, so a button is only for the panels with nothing else to focus.
private func showsBack(_ panel: ServerAddPanel, television: Bool) -> Bool {
    switch panel {
    case .chooseType: false
    case .searching, .connecting: true
    case .signInCode(let code): !television || (!code.offersPassword && code.error == nil)
    case .serversFound, .enterAddress, .signInPassword: !television
    }
}

/// The way of signing in that is shown, where there are two.
private func signInMethod(_ panel: ServerAddPanel) -> SignInMethod? {
    switch panel {
    case .signInPassword: .password
    case .signInCode(let code): code.offersPassword ? .quickConnect : nil
    default: nil
    }
}

private func panelName(_ panel: ServerAddPanel) -> String {
    switch panel {
    case .chooseType: "chooseType"
    case .searching: "searching"
    case .serversFound: "serversFound"
    case .enterAddress: "enterAddress"
    case .connecting: "connecting"
    case .signInCode: "signInCode"
    case .signInPassword: "signInPassword"
    }
}

private func panelTitle(_ panel: ServerAddPanel) -> String {
    switch panel {
    case .chooseType: "Setup Server"
    case .searching(let kind, _), .serversFound(let kind, _), .enterAddress(let kind, _, _): "Setup \(serverLabel(kind)) Server"
    case .connecting(let kind, _): kind.map { "Setup \(serverLabel($0)) Server" } ?? "Setup Server"
    case .signInCode(let code): "Sign in to \(serverLabel(code.kind))"
    case .signInPassword: "Sign in to Jellyfin"
    }
}
