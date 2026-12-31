import CorePresenter
import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The widest the panel gets in a tablet's or desktop's window.
private let panelWidth: CGFloat = 560
/// Choose type, find the server, sign in.
private let serverAddSteps = 3
/// The widest the man on the sofa gets where the panel is under him.
private let centredSofaWidth: CGFloat = 300
/// What Jellyfin's two ways in, or Back, takes of the panel's height with the space beside it.
private let panelExtraHeight: CGFloat = 68
private let toggleLabels: [(method: SignInMethod, label: String)] = [(.password, "Password"), (.quickConnect, "Quick Connect")]

/// The background and title stay; only the panel for `ServerAddState.panel` changes (each lives in `panels/`). One drawing that adapts: two
/// halves on TV, one scrolling column in a narrow window, a centred panel in a wide one.
@Composable
func ServerAddScreen(_ screen: Screen<ServerAddState, ServerAddEvent>, canLeave: Bool) {
    let state = screen.state
    let events = screen.eventSink
    let device = LocalDeviceKind.current
    // At the first step the system's back is left alone: it pops the screen, or leaves the app where this is the first one.
    let canStepBack = state.panel != .chooseType
    // While it looks for servers the step before stays up, and the searching step with its loading board only comes if the search takes a
    // moment: a search that ends at once would otherwise flash two changes in a row.
    let searching = isSearching(state.panel)
    let lastShown = remember { mutableStateOf(state.panel) }
    let slowSearch = remember { mutableStateOf(false) }
    let panel = searching && !slowSearch.value ? lastShown.value : state.panel
    SideEffect {
        events(.shownOn(serverAddDevice(device)))
        if !searching && lastShown.value != state.panel { lastShown.value = state.panel }
    }
    LaunchedEffect(searching) { _ in
        slowSearch.value = false
        guard searching else { return }
        try? await Task.sleep(nanoseconds: 350_000_000)
        if !Task.isCancelled { slowSearch.value = true }
    }
    #if os(Android) || os(Linux) || os(iOS) || os(tvOS) || os(WASI)
    BackHandler(enabled: canStepBack) { events(.backPressed) }
    #endif
    PrepareScene(.plex)
    // The server type's drawn background: it does not follow the titles looked at before.
    GeometricBackground(palette: state.background == .plex ? .plex : .purple) { hazeState in
        Box(Modifier.empty.fillMaxSize().onKeyEvent { event in
            guard canStepBack && event.type == .KeyDown && event.key == Key.Escape else { return false }
            events(.backPressed)
            return true
        }) {
            if device == .tv {
                TwoHalves(panel: panel, hazeState: hazeState, events: events)
            } else if LocalWindowClass.current == .compact {
                OneColumn(panel: panel, hazeState: hazeState, events: events)
            } else if let sitsBeside = platformPanelSitsBeside {
                WindowPanel(panel: panel, sitsBeside: sitsBeside, hazeState: hazeState, events: events)
            } else {
                CentredPanel(panel: panel, hazeState: hazeState, events: events)
            }
            // The later steps have Back in their panel.
            if canLeave && state.panel == .chooseType {
                CornerBackButton(hazeState: hazeState, onClick: { events(.backPressed) })
            }
            SettingsAction(hazeState: hazeState, onClick: { events(.settingsClicked) },
                           modifier: Modifier.empty.align(.topEnd).windowInsetsPadding(.statusBars)
                               .padding(top: TopAppBarDefaults.topPadding, end: screenSidePadding()))
        }
    }
}

/// TV: the title and the man on the sofa on the left; on the right the panel, with the step dots under it.
@Composable
private func TwoHalves(panel: ServerAddPanel, hazeState: HazeState, events: EventSink<ServerAddEvent>) {
    let color = onBackgroundColor()
    let side = screenSidePadding()
    Row(Modifier.empty.fillMaxSize().padding(horizontal: side, vertical: 27), horizontalArrangement: .spacedBy(48),
        verticalAlignment: .center) {
        Column(Modifier.empty.weight(1), horizontalAlignment: .center) {
            PanelTitle(panel) { title in
                BasicText(title, modifier: Modifier.empty.padding(bottom: 48),
                          style: LocalAppTypography.current.displaySmall.copy(color: color, textAlign: .center))
            }
            ManOnSofa(modifier: Modifier.empty.fillMaxWidth())
        }
        Column(Modifier.empty.weight(1).fillMaxHeight(), spacing: 24, horizontalAlignment: .center) {
            BoxWithConstraints(Modifier.empty.weight(1).fillMaxWidth(), contentAlignment: .center) { constraints in
                Column(Modifier.empty.fillMaxWidth().verticalScroll(rememberScrollState()).padding(8), horizontalAlignment: .center) {
                    PanelArea(panel: panel, height: constraints.maxHeight - 16, hazeState: hazeState, events: events)
                }
            }
            StepDots(count: serverAddSteps, current: panelStep(panel))
        }
    }
}

/// A phone: the title, then the panel and its step dots, scrolling, above the keyboard.
@Composable
private func OneColumn(panel: ServerAddPanel, hazeState: HazeState, events: EventSink<ServerAddEvent>) {
    let side = screenSidePadding()
    Column(Modifier.empty.fillMaxSize().safeDrawingPadding().imePadding().verticalScroll(rememberScrollState()), spacing: 24,
           horizontalAlignment: .center) {
        PanelTitle(panel, contentAlignment: .topStart) { title in ScreenHeader(title, modifier: Modifier.empty.fillMaxWidth()) }
        Column(Modifier.empty.fillMaxWidth().padding(start: side, end: side, bottom: 24), spacing: 24, horizontalAlignment: .center) {
            PanelArea(panel: panel, height: nil, hazeState: hazeState, events: events)
            StepDots(count: serverAddSteps, current: panelStep(panel))
        }
    }
}

/// A tablet or a desktop window: the title, the man on the sofa and the panel in the middle.
@Composable
private func CentredPanel(panel: ServerAddPanel, hazeState: HazeState, events: EventSink<ServerAddEvent>) {
    let color = onBackgroundColor()
    Box(Modifier.empty.fillMaxSize().safeDrawingPadding().imePadding(), contentAlignment: .center) {
        Column(Modifier.empty.widthIn(max: panelWidth).fillMaxWidth().verticalScroll(rememberScrollState()).padding(24), spacing: 24,
               horizontalAlignment: .center) {
            PanelTitle(panel) { title in
                BasicText(title, style: LocalAppTypography.current.headlineMedium.copy(color: color, textAlign: .center))
            }
            ManOnSofa(modifier: Modifier.empty.widthIn(max: centredSofaWidth).fillMaxWidth())
            PanelArea(panel: panel, height: nil, hazeState: hazeState, events: events)
            StepDots(count: serverAddSteps, current: panelStep(panel))
        }
    }
}

/// The same where the platform puts the panel beside the title in a low window. The whole window scrolls, so there is one scrollbar, at its
/// edge. Its content is composed while measuring, which gives a text field its new text a step late and leaves the cursor behind: only for a
/// platform whose fields keep their own cursor.
@Composable
private func WindowPanel(panel: ServerAddPanel, sitsBeside: @escaping (CGFloat, CGFloat) -> Bool, hazeState: HazeState, events: EventSink<ServerAddEvent>) {
    BoxWithConstraints(Modifier.empty.fillMaxSize().safeDrawingPadding().imePadding()) { constraints in
        let beside = sitsBeside(constraints.maxWidth, constraints.maxHeight)
        // Smaller gaps in a low window, so that Back is in view too.
        let short = beside && constraints.maxHeight < 720
        Column(Modifier.empty.fillMaxSize().verticalScroll(rememberScrollState())) {
            // In the middle while it fits.
            Box(Modifier.empty.fillMaxWidth().heightIn(min: constraints.maxHeight), contentAlignment: .center) {
                if beside {
                    Row(Modifier.empty.widthIn(max: 2 * panelWidth).fillMaxWidth().padding(horizontal: 24, vertical: short ? 8 : 24), horizontalArrangement: .spacedBy(48),
                        verticalAlignment: .center) {
                        Column(Modifier.empty.weight(1), spacing: 24, horizontalAlignment: .center) { CentredHeading(panel: panel) }
                        Column(Modifier.empty.weight(1), spacing: short ? 12 : 24, horizontalAlignment: .center) {
                            CompositionLocalProvider(LocalShortWindow.provides(short)) {
                                PanelArea(panel: panel, height: nil, hazeState: hazeState, events: events)
                            }
                            StepDots(count: serverAddSteps, current: panelStep(panel))
                        }
                    }
                } else {
                    Column(Modifier.empty.widthIn(max: panelWidth).fillMaxWidth().padding(24), spacing: 24, horizontalAlignment: .center) {
                        CentredHeading(panel: panel)
                        PanelArea(panel: panel, height: nil, hazeState: hazeState, events: events)
                        StepDots(count: serverAddSteps, current: panelStep(panel))
                    }
                }
            }
        }
    }
}

@Composable
private func CentredHeading(panel: ServerAddPanel) {
    let color = onBackgroundColor()
    PanelTitle(panel) { title in
        BasicText(title, style: LocalAppTypography.current.headlineMedium.copy(color: color, textAlign: .center))
    }
    ManOnSofa(modifier: Modifier.empty.widthIn(max: centredSofaWidth).fillMaxWidth())
}

/// Set where the window is so low that the code panel has to be small.
let LocalShortWindow = compositionLocalOf { false }

/// Jellyfin's choice of how to sign in, the panel for this step (cross-fading between steps), and Back.
@Composable
private func PanelArea(panel: ServerAddPanel, height: CGFloat?, hazeState: HazeState, events: EventSink<ServerAddEvent>) {
    let television = LocalDeviceKind.current == .tv
    // Where the height is given, every step's panel takes all of it: the searching board sits at the bottom, the others in the middle.
    let extras = (signInMethod(panel) != nil ? panelExtraHeight : 0) + (showsBack(panel, television: television) ? panelExtraHeight : 0)
    let panelHeight = max((height ?? 0) - extras, 0)
    Column(Modifier.empty.fillMaxWidth(), spacing: LocalShortWindow.current ? 10 : 20, horizontalAlignment: .center) {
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

/// The step dot that is lit for a panel.
private func panelStep(_ panel: ServerAddPanel) -> Int {
    switch panel {
    case .chooseType: 0
    case .searching, .serversFound, .accountServers, .enterAddress, .connecting, .connectedPartly: 1
    case .signInCode, .signInPassword: 2
    }
}

private func isSearching(_ panel: ServerAddPanel) -> Bool {
    if case .searching = panel { return true }
    return false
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

/// The screen's title, cross-fading when the step changes it.
@Composable
private func PanelTitle(_ panel: ServerAddPanel, contentAlignment: Alignment = .center, content: @escaping (String) -> Void) {
    AnimatedContent(panelTitle(panel),
                    transitionSpec: { _ in fadeIn(animationSpec: .tween(durationMillis: 240, delayMillis: 80))
                        .togetherWith(fadeOut(animationSpec: .tween(durationMillis: 160))).using(SizeTransform(clip: false)) },
                    contentAlignment: contentAlignment) { _, title in
        content(title)
    }
}

private func panelTitle(_ panel: ServerAddPanel) -> String {
    switch panel {
    case .chooseType: "Setup Server"
    case .searching(let kind, _), .serversFound(let kind, _), .accountServers(let kind, _, _, _), .enterAddress(let kind, _, _),
         .connectedPartly(let kind, _, _): "Setup \(serverLabel(kind)) Server"
    case .connecting(let kind, _): kind.map { "Setup \(serverLabel($0)) Server" } ?? "Setup Server"
    case .signInCode(let code): "Sign in to \(serverLabel(code.kind))"
    case .signInPassword: "Sign in to Jellyfin"
    }
}
