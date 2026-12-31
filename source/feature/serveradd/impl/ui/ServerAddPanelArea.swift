import CorePresenter
import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// What Jellyfin's two ways in, or Back, takes of the panel's height with the space beside it.
private let panelExtraHeight: CGFloat = 68
private let toggleLabels: [(method: SignInMethod, label: String)] = [(.password, "Password"), (.quickConnect, "Quick Connect")]

/// Jellyfin's choice of how to sign in, the panel for this step (cross-fading between steps), and Back.
@Composable
func PanelArea(panel: ServerAddPanel, height: CGFloat?, hazeState: HazeState, events: EventSink<ServerAddEvent>) {
    let television = LocalDeviceKind.current == .tv
    // Where the height is given, every step's panel takes all of it: the searching board sits at the bottom, the others in the middle.
    let extras = (signInMethod(panel) != nil ? panelExtraHeight : 0) + (showsBack(panel, television: television) ? panelExtraHeight : 0)
    let panelHeight = max((height ?? 0) - extras, 0)
    Column(Modifier.empty.fillMaxWidth(), spacing: 20, horizontalAlignment: .center) {
        if let method = signInMethod(panel) {
            // Outside the cross-fade, so it keeps the focus while the panel under it changes. With a remote the code panel has nothing
            // else to hold it.
            PlatformSegmented(toggleLabels.map(\.label), selected: toggleLabels.firstIndex { $0.method == method } ?? 0,
                              onSelect: { index in events(.methodPicked(toggleLabels[index].method)) }) {
                ToggleGroup(toggleLabels.enumerated().map { Toggle(label: $0.element.label, key: $0.offset, selected: $0.element.method == method) },
                            hazeState: hazeState, onClick: { toggle in events(.methodPicked(toggleLabels[toggle.key].method)) },
                            requestInitialFocus: television && method == .quickConnect)
            }
        }
        AnimatedContent(panel, modifier: Modifier.empty.fillMaxWidth(),
                        transitionSpec: { scope in panelTransition(from: scope.initialState, to: scope.targetState) },
                        contentAlignment: .topCenter,
                        // Typing or a new server found updates the panel in place; only a new step animates.
                        contentKey: { panelName($0) }) { _, shown in
            Box(Modifier.empty.fillMaxWidth().heightIn(min: panelHeight),
                contentAlignment: isSearching(shown) ? .bottomCenter : .center) {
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
    case .searching(_, let message):
        SearchingPanel(message: message, hazeState: hazeState)
    case .serversFound(let kind, let servers):
        ServersFoundPanel(kind: kind, servers: servers, hazeState: hazeState, onServerPicked: { events(.serverPicked($0)) },
                          onEnterAddress: { events(.enterAddressClicked) })
    case .accountServers(let kind, let servers, let ticked, let error):
        AccountServersPanel(kind: kind, servers: servers, ticked: ticked, error: error, hazeState: hazeState,
                            onServerToggled: { events(.serverToggled($0)) }, onConnect: { events(.connectSelectedClicked) },
                            onEnterAddress: { events(.enterAddressClicked) })
    case .enterAddress(_, let address, let error):
        EnterAddressPanel(address: address, error: error, hazeState: hazeState, onAddressChanged: { events(.addressChanged($0)) },
                          onConnect: { events(.connectClicked) })
    case .connecting(_, let name):
        ConnectingPanel(name: name, hazeState: hazeState)
    case .connectedPartly(_, let name, let notice):
        ConnectingPanel(name: name, hazeState: hazeState, notice: notice)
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
    let modifier = panelButton().focusRequester(focus)
    PlatformButton("Back", onClick: onClick, modifier: modifier, prominent: false) {
        HourGlassButton("Back", hazeState: hazeState, onClick: onClick, modifier: modifier)
    }
}

/// On TV the remote's Back does it, so a button is only for the panels with nothing else to focus.
private func showsBack(_ panel: ServerAddPanel, television: Bool) -> Bool {
    switch panel {
    case .chooseType, .connectedPartly: false
    case .searching, .connecting: true
    case .signInCode(let code): !television || (!code.offersPassword && code.error == nil)
    case .serversFound, .accountServers, .enterAddress, .signInPassword: !television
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
    case .accountServers: "accountServers"
    case .enterAddress: "enterAddress"
    case .connecting: "connecting"
    case .connectedPartly: "connectedPartly"
    case .signInCode: "signInCode"
    case .signInPassword: "signInPassword"
    }
}

/// How far along the steps a panel is: a later one comes in from the right, an earlier one from the left.
private func panelDepth(_ panel: ServerAddPanel) -> Int {
    switch panel {
    case .chooseType: 0
    case .searching, .serversFound, .accountServers: 1
    case .enterAddress: 2
    case .connecting, .connectedPartly: 3
    case .signInCode, .signInPassword: 4
    }
}

/// One step to the next: the old panel slides a little aside and fades while the new one slides in from the side it comes from, and the
/// space they take changes smoothly, so what is under them (Back) glides, not jumps.
private func panelTransition(from initial: ServerAddPanel, to target: ServerAddPanel) -> ContentTransform {
    let forward: CGFloat = panelDepth(target) >= panelDepth(initial) ? 1 : -1
    let move = AnimationSpec.tween(durationMillis: 320)
    let enter = slideInHorizontally(animationSpec: move, initialOffsetX: { width in forward * width / 5 })
        + fadeIn(animationSpec: .tween(durationMillis: 240, delayMillis: 80))
    let exit = slideOutHorizontally(animationSpec: move, targetOffsetX: { width in -forward * width / 5 })
        + fadeOut(animationSpec: .tween(durationMillis: 160))
    return enter.togetherWith(exit).using(SizeTransform(clip: false) { _, _ in .tween(durationMillis: 320) })
}
