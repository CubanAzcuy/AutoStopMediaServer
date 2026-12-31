import CorePresenter
import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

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
    #if os(Android) || os(Linux) || os(iOS) || os(tvOS)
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

private func serverAddDevice(_ device: DeviceKind) -> ServerAddDevice {
    switch device {
    case .tv: .tv
    case .phone: .phone
    case .desk: .desk
    }
}

func isSearching(_ panel: ServerAddPanel) -> Bool {
    if case .searching = panel { return true }
    return false
}
