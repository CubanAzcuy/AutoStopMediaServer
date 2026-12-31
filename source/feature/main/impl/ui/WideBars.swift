import CorePresenter
import CoreUI
import CoreUILogic
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Between Back and the search field.
private let searchBackGap: CGFloat = 12

/// The TV style's bar: the glass tray of tabs at the top, with the gear and the avatar at its end. Call it in the screen's `Box`.
@Composable
func WideBars(_ state: MainState, hazeState: HazeState, tray: TabTrayState, contentFocus: FocusRequester, events: EventSink<MainEvent>,
              onBack: @escaping () -> Void) {
    // With only Home the tray has no tabs, so the avatar stands alone where the tray's end is.
    if state.homeOnly {
        if let account = state.account {
            Box(Modifier.empty.align(.topEnd).windowInsetsPadding(.statusBars).padding(top: avatarTop, end: screenSidePadding())) {
                AccountAvatar(account, onClick: { events(.accountClicked) })
            }
        }
    } else {
        PlatformTopTabs(tabItems(state), onClick: { tabPicked($0.key, state: state, events: events) }, end: {
            Row(spacing: TopAppBarDefaults.actionSpacing, verticalAlignment: .center) {
                BarEnd(account: state.account, hazeState: hazeState, events: events)
            }
        }) {
            Box(Modifier.empty.onKeyEvent { event in down(event, to: contentFocus) }) {
                CenterAlignedTopAppBar(center: {
                    SearchTrayRow(searching: tray.isSearchActive, hazeState: hazeState, onBack: onBack) {
                        Tray(state, hazeState: hazeState, tray: tray, events: events)
                    }
                }, actions: {
                    BarEnd(account: state.account, hazeState: hazeState, events: events)
                })
            }
        }
    }
}

/// The tabs. Picking Search wipes the field across the tray, which keeps its size.
@Composable
private func Tray(_ state: MainState, hazeState: HazeState, tray: TabTrayState, events: EventSink<MainEvent>) {
    // The tray adds its own Search, which opens the field.
    TabTray(toggles(for: state.tabs, selected: state.selected),
            onTabSelected: { toggle in tabPicked(toggle.key, state: state, events: events) },
            hazeState: hazeState, state: tray, searchPosition: .end,
            onSearchActiveChange: { events(.searchActiveChanged($0)) },
            onQueryChange: { events(.searchChanged($0, submitted: false)) },
            onSearch: { events(.searchChanged($0, submitted: true)) },
            showsMic: false, requestInitialFocus: LocalInputStyle.current == .remote, solidBlur: true)
}

/// The tray with, while the field has taken the tabs' place, Back right before it: a finger or a mouse leaves the search there. As much room
/// follows the tray as the button takes, so the field stays in the middle of the window.
@Composable
private func SearchTrayRow(searching: Bool, hazeState: HazeState, onBack: @escaping () -> Void, tray: @escaping () -> Void) {
    let backWidth = remember { mutableStateOf(CGFloat(0)) }
    let shown = searching && showsBackButton(layout: LocalLayoutStyle.current, input: LocalInputStyle.current)
    Row(spacing: searchBackGap, verticalAlignment: .center) {
        if shown {
            GlassBackButton(hazeState: hazeState, onClick: onBack, modifier: Modifier.empty.onSizeChanged { backWidth.value = $0.width })
        }
        tray()
        if shown { Spacer(Modifier.empty.width(backWidth.value)) }
    }
}
