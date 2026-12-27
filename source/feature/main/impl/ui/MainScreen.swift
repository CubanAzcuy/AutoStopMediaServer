import CorePresenter
import CoreUI
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A stand-in until the bar is drawn: the screens in `content`, and under them the tabs, the account and its menu as plain buttons. It has its
/// own background, in the signed-in server's colours, as the add-server screen has: keep that when the shell is drawn.
@Composable
public func MainScreen(screen: Screen<MainState, MainEvent>, content: @escaping () -> Void) {
    BackdropBackground(palette: screen.state.serverKind == .plex ? .plex : .purple) { hazeState in
        CompositionLocalProvider(LocalHazeState.provides(hazeState)) {
            ShellStandIn(screen: screen, hazeState: hazeState, content: content)
        }
    }
}

@Composable
private func ShellStandIn(screen: Screen<MainState, MainEvent>, hazeState: HazeState, content: @escaping () -> Void) {
    let state = screen.state
    let style = LocalAppTypography.current.titleMedium.copy(color: onBackgroundColor())
    Column(Modifier.empty.fillMaxSize().safeDrawingPadding(), spacing: 8) {
        Box(Modifier.empty.fillMaxWidth().weight(1)) { content() }
        if let confirm = state.leaveConfirm {
            BasicText(confirm.title, style: style)
            HourGlassButton("Leave", hazeState: hazeState, onClick: { screen.eventSink(.leaveAnswered(leave: true)) })
            HourGlassButton("Keep watching", hazeState: hazeState, onClick: { screen.eventSink(.leaveAnswered(leave: false)) })
        }
        if let rows = state.accountMenu {
            for row in rows {
                key(row.label) {
                    HourGlassButton(row.label, hazeState: hazeState,
                                    onClick: { screen.eventSink(row == .switchAccount ? .switchAccountClicked : .signOutClicked) })
                }
            }
        }
        Row(Modifier.empty.fillMaxWidth(), spacing: 8) {
            for tab in state.tabs {
                key(tab) {
                    HourGlassButton(tab.label, hazeState: hazeState, onClick: { screen.eventSink(.tabSelected(tab)) })
                }
            }
            if let account = state.account {
                HourGlassButton(account.name, hazeState: hazeState,
                                onClick: { screen.eventSink(state.accountMenu == nil ? .accountClicked : .menuDismissed) })
            }
        }
    }
}
