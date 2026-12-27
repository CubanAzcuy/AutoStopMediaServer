import CorePresenter
import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The widest the column gets in a tablet's or computer's window.
private let columnWidth: CGFloat = 640

/// The placeholder Home: who is signed in, the server's libraries as glass cards, Switch account and Sign out.
@Composable
public func HomeScreen(screen: Screen<HomeState, HomeEvent>) {
    let state = screen.state
    let hazeState = LocalHazeState.current
    let television = LocalDeviceKind.current == .tv
    let side = screenSidePadding()
    let start: CGFloat = television ? 96 : side
    let first = remember { FocusRequester() }
    let scroll = rememberScrollState()

    LaunchedEffect(state.account?.id ?? "") { _ in _ = await first.requestWhenReady() }

    Box(Modifier.empty.fillMaxSize().safeDrawingPadding().verticalScroll(scroll), contentAlignment: television ? .topStart : .topCenter) {
        Column(Modifier.empty.widthIn(max: columnWidth + start + side).fillMaxWidth().padding(bottom: 24), spacing: 16) {
            ScreenHeader("Home", hint: state.signingOut ? "Signing out…" : nil, top: television ? 48 : nil)
            Column(Modifier.empty.fillMaxWidth().padding(start: start, end: side), spacing: 16) {
                if let account = state.account {
                    HomeAccountCard(account: account, hazeState: hazeState)
                }
                FlowRow(horizontalArrangement: .spacedBy(16), verticalArrangement: .spacedBy(12)) {
                    HourGlassButton("Switch account", hazeState: hazeState, onClick: { screen.eventSink(.switchAccountClicked) },
                                    modifier: Modifier.empty.focusRequester(first).heightIn(min: 48))
                    HourGlassButton("Sign out", hazeState: hazeState, onClick: { screen.eventSink(.signOutClicked) },
                                    modifier: Modifier.empty.heightIn(min: 48), enabled: !state.signingOut)
                }
                HomeLibraryList(libraries: state.libraries, hazeState: hazeState) { screen.eventSink(.retryClicked) }
            }
        }
    }
}

@Composable
private func HomeAccountCard(account: HomeAccount, hazeState: HazeState) {
    let typography = LocalAppTypography.current
    let ink = LocalGlassColors.current.onGlass
    let kind = account.kind == .plex ? "Plex" : "Jellyfin"
    HourGlassCard(hazeState: hazeState, modifier: Modifier.empty.fillMaxWidth(), spacing: 0, contentPadding: 16) {
        Row(Modifier.empty.fillMaxWidth(), spacing: 14, verticalAlignment: .center) {
            Avatar(userId: account.id, name: account.name, size: 48)
            Column(Modifier.empty.weight(1), spacing: 2) {
                BasicText(account.name, style: typography.titleLarge.copy(color: ink), overflow: .ellipsis, maxLines: 1)
                BasicText("\(account.serverName) · \(kind)", style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.75)),
                          overflow: .ellipsis, maxLines: 1)
            }
        }
    }
}

@Composable
private func HomeLibraryList(libraries: HomeLibraries, hazeState: HazeState, onRetry: @escaping () -> Void) {
    let typography = LocalAppTypography.current
    let color = onBackgroundColor()
    switch libraries {
    case .loading:
        BasicText("Loading libraries…", style: typography.bodyLarge.copy(color: color))
    case .failed(let reason):
        BasicText(reason, style: typography.bodyLarge.copy(color: color))
        HourGlassButton("Retry", hazeState: hazeState, onClick: onRetry, modifier: Modifier.empty.heightIn(min: 48))
    case .loaded(let found):
        if found.isEmpty {
            BasicText("This server has no film or show libraries.", style: typography.bodyLarge.copy(color: color))
        }
        for library in found {
            key(library.id) {
                LibraryCard(library: library, hazeState: hazeState)
            }
        }
    }
}

@Composable
private func LibraryCard(library: Library, hazeState: HazeState) {
    let typography = LocalAppTypography.current
    let ink = LocalGlassColors.current.onGlass
    // With a remote a card is a focus stop, so that a long list can be scrolled. There is nothing to open yet.
    let onClick: (() -> Void)? = LocalInputStyle.current == .remote ? {} : nil
    HourGlassCard(hazeState: hazeState, modifier: Modifier.empty.fillMaxWidth(), spacing: 2, contentPadding: 16, onClick: onClick) {
        BasicText(library.name, style: typography.titleMedium.copy(color: ink), overflow: .ellipsis, maxLines: 1)
        // A library named after its kind says it once.
        let kind = library.type == .movies ? "Movies" : "Shows"
        if library.name != kind { BasicText(kind, style: typography.bodySmall.copy(color: ink.copy(alpha: 0.7))) }
    }
}
