import CorePresenter
import CoreUI
import CoreUILogic
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Between Back and the search field.
private let searchBackGap: CGFloat = 12

/// The avatar's size at the top of the shell.
private let avatarSize: CGFloat = 36
/// Where the avatar stands without a tray: in the middle of where the bar would be.
private let avatarTop = TopAppBarDefaults.topPadding + (TopAppBarDefaults.height - avatarSize) / 2

/// Presentational only: the screens in `content`, with the one bar over them (the tabs, the account) and the account's sheets. Its own
/// background, in the app's own colours whatever the server (the server's colours are for signing in).
///
/// In the phone style a bar at the top names the section, with the avatar at its end, and the tabs float in a bar at the bottom; in the TV
/// style the glass tray is at the top with the avatar at its end. The screens fill the window and keep their content clear of the bars themselves, so it scrolls behind the glass.
@Composable
public func MainScreen(screen: Screen<MainState, MainEvent>, content: @escaping () -> Void) {
    // What the showing tab's list has scrolled under the phone's top bar.
    let topBarScroll = remember { TopBarScroll() }
    let palette: GeometricPalette = screen.state.serverKind == .plex ? .plex : .purple
    BackdropBackground(palette: palette, modifier: underPlatformTopBar()) { hazeState in
        CompositionLocalProvider(LocalHazeState.provides(hazeState), LocalTopBarScroll.provides(topBarScroll)) {
            PlatformAccent(palette: palette) {
                Shell(screen: screen, hazeState: hazeState, content: content)
            }
        }
    }
}

@Composable
private func Shell(screen: Screen<MainState, MainEvent>, hazeState: HazeState, content: @escaping () -> Void) {
    let state = screen.state
    let phone = LocalLayoutStyle.current == .phone
    let remote = LocalInputStyle.current == .remote
    // The TV style's tray: the tabs, and the Search tab whose field takes their place.
    let tray = rememberTabTrayState()
    // The keyboard's letters, for the list in front.
    let listKeys = remember { ListKeys() }
    // Where Down from the top bar goes. The content reaches up under the bar, so the focus search alone never finds it.
    let contentFocus = remember { FocusRequester() }
    // A keyboard's keys since the last touch: its Back goes the way a remote's does.
    // Saved: the shell is made again after a title's page.
    let keysUsed = rememberSaveable { mutableStateOf(false) }
    SearchFieldFollowsTab(state.selected, tray: tray)
    let tabs = state.tabs.enumerated().map { index, tab in
        TabItem(key: index, label: tab.label, icon: iconOf(tab), selected: tab == state.selected)
    }
    // The tray adds its own Search, which opens the field.
    let trayToggles: [Toggle] = toggles(for: state.tabs, selected: state.selected)
    let onTab = { (item: TabItem) in
        if item.key < state.tabs.count { screen.eventSink(.tabSelected(state.tabs[item.key])) }
    }

    // Back from the content goes up to the tray first (with a remote or a keyboard); from the tray, or where there is none, to the accounts.
    let goBack = {
        if !phone && tray.isSearchActive {
            // Closes the field (and goes back to the tab before) instead of leaving Main.
            tray.closeSearch()
            screen.eventSink(.searchActiveChanged(false))
        } else if backGoesToTray(remote: remote, keysUsed: keysUsed.value, phone: phone, homeOnly: state.homeOnly, trayHasFocus: tray.hasFocus) {
            tray.requestFocus()
        } else {
            screen.eventSink(.left)
        }
    }
    // Composed before the content, so a screen's own BackHandler wins. Only while the shell is the screen on top: Apple's back swipe draws it
    // again under the page being swiped away, and the swipe is that page's.
    let onTop = LocalLifecycle.current.currentState == .resumed
    // Where Back walks through the tabs, this takes it only to close an open search field.
    BackHandler(enabled: onTop && (!tabsAreKeptInHistory || (!phone && tray.isSearchActive))) { goBack() }

    Box(Modifier.empty.fillMaxSize()
        .onPreviewKeyEvent { event in
            noteKeys(event, in: keysUsed)
            return heard(event, by: listKeys)
        }
        // A keyboard's Escape: left to the focus it only steps out of the group that has it, and is used up.
        .onKeyEvent { event in
            guard onTop, event.key == Key.Escape else { return false }
            if event.type == .keyDown { goBack() }
            return true
        }
        .noteTouches(keysUsed)) {
        Box(Modifier.empty.fillMaxSize()
            .glassSource(hazeState, zIndex: 1)
            .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))
            .focusRequester(contentFocus)
            .focusGroup()) {
            CompositionLocalProvider(LocalListKeys.provides(listKeys)) { content() }
        }
        if phone {
            GlassTopBar(state.homeOnly ? MainTab.home.label : state.selected.label, hazeState: hazeState,
                        modifier: Modifier.empty.align(.topCenter), end: {
                if let account = state.account {
                    AccountAvatar(account, onClick: { screen.eventSink(.accountClicked) })
                }
            }, titleOnScroll: !state.homeOnly && (state.selected == .movies || state.selected == .shows))
            if !state.homeOnly {
                GlassTabBar(tabs, hazeState: hazeState, onClick: onTab, modifier: Modifier.empty.align(.bottomCenter))
            }
        } else {
            // With only Home the tray has no tabs, so the avatar stands alone where the tray's end is.
            if state.homeOnly {
                if let account = state.account {
                    Box(Modifier.empty.align(.topEnd).windowInsetsPadding(.statusBars).padding(top: avatarTop, end: screenSidePadding())) {
                        AccountAvatar(account, onClick: { screen.eventSink(.accountClicked) })
                    }
                }
            } else {
                PlatformTopTabs(tabs, onClick: onTab, end: {
                    Row(spacing: TopAppBarDefaults.actionSpacing, verticalAlignment: .center) {
                        BarEnd(account: state.account, hazeState: hazeState, events: screen.eventSink)
                    }
                }) {
                    Box(Modifier.empty.onKeyEvent { event in down(event, to: contentFocus) }) {
                        CenterAlignedTopAppBar(center: {
                            SearchTrayRow(searching: tray.isSearchActive, hazeState: hazeState, onBack: goBack) {
                            // Picking Search wipes the field across the tray, which keeps its size.
                            TabTray(trayToggles,
                                    onTabSelected: { toggle in
                                        if toggle.key < state.tabs.count { screen.eventSink(.tabSelected(state.tabs[toggle.key])) }
                                    },
                                    hazeState: hazeState, state: tray, searchPosition: .end,
                                    onSearchActiveChange: { screen.eventSink(.searchActiveChanged($0)) },
                                    onQueryChange: { screen.eventSink(.searchChanged($0, submitted: false)) },
                                    onSearch: { screen.eventSink(.searchChanged($0, submitted: true)) },
                                    showsMic: false, requestInitialFocus: remote, solidBlur: true)
                            }
                        }, actions: {
                            BarEnd(account: state.account, hazeState: hazeState, events: screen.eventSink)
                        })
                    }
                }
            }
        }
        if state.signingOut {
            SigningOut(hazeState: hazeState)
        }
    }

    if let rows = state.accountMenu, let account = state.account {
        // The TV style has the gear in its tray instead of a row.
        AccountSheet(account, rows: phone ? rows : rows.filter { $0 != .settings }, onPick: { row in
            screen.eventSink(eventOf(row))
        }, onDismiss: { screen.eventSink(.menuDismissed) })
    }
    if let confirm = state.leaveConfirm {
        LeaveSheet(confirm, onAnswer: { leave in screen.eventSink(.leaveAnswered(leave: leave)) })
    }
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

/// The search field follows the tab showing: open on Search (however it was reached), closed otherwise.
@Composable
private func SearchFieldFollowsTab(_ selected: MainTab, tray: TabTrayState) {
    LaunchedEffect(selected) { _ in
        if selected == .search { tray.openSearch() } else if tray.isSearchActive { tray.closeSearch() }
    }
}

/// Down, unused by the top bar, goes into the content.
private func down(_ event: KeyEvent, to content: FocusRequester) -> Bool {
    event.type == .keyDown && event.key == Key.DirectionDown && content.requestFocus()
}

/// A keyboard's key, not the Back key itself (a phone's or a tablet's Back button sends that), says keys are in use.
private func noteKeys(_ event: KeyEvent, in keysUsed: MutableState<Bool>) {
    if event.type == .keyDown && event.key != Key.Back && !keysUsed.value { keysUsed.value = true }
}

extension Modifier {
    /// A touch or a click says they aren't any more. It only looks: it takes nothing from what is under it.
    fileprivate __consuming func noteTouches(_ keysUsed: MutableState<Bool>) -> Modifier {
        pointerInput(true) { scope in
            try await scope.awaitPointerEventScope { events in
                while true {
                    let event = try await events.awaitPointerEvent(.initial)
                    if event.changes.contains(where: \.pressed) && keysUsed.value { keysUsed.value = false }
                }
            }
        }
    }
}

/// A key press on its way in: offered to the list in front.
private func heard(_ event: KeyEvent, by listKeys: ListKeys) -> Bool {
    // With Ctrl held, Android names no character: F is known by its key.
    guard event.type == .keyDown, let character = event.characters.first ?? (event.key == Key.F ? "f" : nil) else { return false }
    return listKeys.pressed(character, command: event.isCtrlPressed || event.isMetaPressed, otherModifier: event.isAltPressed)
}

/// A toggle per tab except Search; its key is the tab's place in `tabs`.
private func toggles(for tabs: [MainTab], selected: MainTab) -> [Toggle] {
    var made: [Toggle] = []
    for (index, tab) in tabs.enumerated() where tab != .search {
        made.append(Toggle(label: tab.label, key: index, selected: tab == selected))
    }
    return made
}

private func iconOf(_ tab: MainTab) -> CircleIcon {
    switch tab {
    case .home: .home
    case .movies: .movies
    case .shows: .shows
    case .search: .search
    }
}

/// What's at the tray's end: the gear (Settings), then the account.
@Composable
private func BarEnd(account: MainAccount?, hazeState: HazeState, events: EventSink<MainEvent>) {
    SettingsAction(hazeState: hazeState, onClick: { events(.settingsClicked) })
    if let account {
        AccountAvatar(account, onClick: { events(.accountClicked) })
    }
}

private func eventOf(_ row: AccountMenuRow) -> MainEvent {
    switch row {
    case .settings: .settingsClicked
    case .switchAccount: .switchAccountClicked
    case .signOut: .signOutClicked
    }
}

@Composable
private func AccountAvatar(_ account: MainAccount, onClick: @escaping () -> Void) {
    Avatar(userId: account.id, name: account.name, imageUrl: account.pictureUrl, size: avatarSize, onClick: onClick)
}

@Composable
private func SigningOut(hazeState: HazeState) {
    let colors = LocalGlassColors.current
    Box(Modifier.empty.fillMaxSize(), contentAlignment: .center) {
        HourGlassCard(hazeState: hazeState, contentPadding: 16, tint: colors.shade(0.55)) {
            BasicText("Signing out…", style: LocalAppTypography.current.titleMedium.copy(color: colors.onGlass))
        }
    }
}
