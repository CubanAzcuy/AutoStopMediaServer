import CorePresenter
import CoreUI
import CoreUILogic
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The avatar's size at the top of the screen.
let avatarSize: CGFloat = 36
/// Where the avatar stands without a tray: in the middle of where the bar would be.
let avatarTop = TopAppBarDefaults.topPadding + (TopAppBarDefaults.height - avatarSize) / 2

/// Presentational only: the screens in `content`, with the one bar over them (the tabs, the
/// account) and the account's sheets. Its own background, in the app's own colours whatever the
/// server (the server's colours are for signing in).
///
/// In the phone style a bar at the top names the section, with the avatar at its end, and the tabs
/// float in a bar at the bottom; in the TV style the glass tray is at the top with the avatar at
/// its end. The screens fill the window and keep their content clear of the bars themselves, so it
/// scrolls behind the glass.
@Composable
public func MainScreen(
    screen: Screen<MainState, MainEvent>,
    modifier: Modifier = .empty,
    content: @escaping () -> Void,
) {
    // What the showing tab's list has scrolled under the phone's top bar.
    let topBarScroll = remember { TopBarScroll() }
    let palette: GeometricPalette = screen.state.serverKind == .plex ? .plex : .purple
    // The platform's bar on a Mac too: the tabs are in it there.
    CompositionLocalProvider(LocalSystemTopBar.provides(true)) {
        BackdropBackground(modifier: modifier.then(underPlatformTopBar()), palette: palette) {
            hazeState in
            CompositionLocalProvider(
                LocalHazeState.provides(hazeState),
                LocalTopBarScroll.provides(topBarScroll),
            ) {
                PlatformAccent(palette: palette) {
                    MainFrame(screen: screen, hazeState: hazeState, content: content)
                }
            }
        }
    }
}

/// The screens in `content` with the keys and Back seen to, the bars of the layout's style over
/// them, and the account's sheets.
@Composable
private func MainFrame(
    screen: Screen<MainState, MainEvent>,
    hazeState: HazeState,
    content: @escaping () -> Void,
) {
    let state = screen.state
    let phone = LocalLayoutStyle.current == .phone
    let remote = LocalInputStyle.current == .remote
    // The TV style's tray: the tabs, and the Search tab whose field takes their place.
    let tray = rememberTabTrayState()
    // The keyboard's letters, for the list in front.
    let listKeys = remember { ListKeys() }
    // Where Down from the top bar goes. The content reaches up under the bar, so the focus search
    // alone never finds it.
    let contentFocus = remember { FocusRequester() }
    // A keyboard's keys since the last touch: its Back goes the way a remote's does.
    // Saved: this is made again after a title's page.
    let keysUsed = rememberSaveable { mutableStateOf(false) }
    SearchFieldFollowsTab(state.selected, tray: tray)
    let onBack = {
        goBack(
            state: state,
            phone: phone,
            remote: remote,
            keysUsed: keysUsed.value,
            tray: tray,
            events: screen.eventSink,
        )
    }
    // Composed before the content, so a screen's own BackHandler wins. Only while this is the
    // screen on top: Apple's back swipe draws it again under the page being swiped away, and the
    // swipe is that page's.
    let onTop = LocalLifecycle.current.currentState == .resumed
    // Where Back walks through the tabs, this takes it only to close an open search field.
    BackHandler(enabled: onTop && (!tabsAreKeptInHistory || (!phone && tray.isSearchActive))) {
        onBack()
    }

    Box(
        Modifier.empty.fillMaxSize()
            .mainKeys(keysUsed: keysUsed, listKeys: listKeys, onTop: onTop, onEscape: onBack)
    ) {
        UnderBars(hazeState: hazeState, focus: contentFocus, listKeys: listKeys, content: content)
        Bars(
            state,
            hazeState: hazeState,
            tray: tray,
            contentFocus: contentFocus,
            events: screen.eventSink,
            onBack: onBack,
        )
    }
    MainSheets(state, phone: phone, events: screen.eventSink)
}

/// The bars of the layout's style over the screens, and what says a sign-out is going on.
@Composable
private func Bars(
    _ state: MainState,
    hazeState: HazeState,
    tray: TabTrayState,
    contentFocus: FocusRequester,
    events: EventSink<MainEvent>,
    onBack: @escaping () -> Void,
) {
    if LocalLayoutStyle.current == .phone {
        PhoneBars(state, hazeState: hazeState, events: events)
    } else {
        WideBars(
            state,
            hazeState: hazeState,
            tray: tray,
            contentFocus: contentFocus,
            events: events,
            onBack: onBack,
        )
    }
    if state.signingOut {
        SigningOut(hazeState: hazeState)
    }
}

/// The screens themselves, which the bars' glass blurs.
@Composable
private func UnderBars(
    hazeState: HazeState,
    focus: FocusRequester,
    listKeys: ListKeys,
    content: @escaping () -> Void,
) {
    Box(
        Modifier.empty.fillMaxSize()
            .glassSource(hazeState, zIndex: 1)
            .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))
            .focusRequester(focus)
            .focusGroup()
    ) {
        CompositionLocalProvider(LocalListKeys.provides(listKeys)) { content() }
    }
}

/// Back from the content goes up to the tray first (with a remote or a keyboard); from the tray, or
/// where there is none, to the accounts.
private func goBack(
    state: MainState,
    phone: Bool,
    remote: Bool,
    keysUsed: Bool,
    tray: TabTrayState,
    events: EventSink<MainEvent>,
) {
    if !phone && tray.isSearchActive {
        // Closes the field (and goes back to the tab before) instead of leaving Main.
        tray.closeSearch()
        events(.searchActiveChanged(false))
    } else if backGoesToTray(
        remote: remote,
        keysUsed: keysUsed,
        phone: phone,
        homeOnly: state.homeOnly,
        trayHasFocus: tray.hasFocus,
    ) {
        tray.requestFocus()
    } else {
        events(.left)
    }
}

/// The account's menu, and the question a timed account gets before it leaves.
@Composable
private func MainSheets(_ state: MainState, phone: Bool, events: EventSink<MainEvent>) {
    if let rows = state.accountMenu, let account = state.account {
        // The TV style has the gear in its tray instead of a row.
        AccountSheet(
            account,
            rows: phone ? rows : rows.filter { $0 != .settings },
            onPick: { row in
                events(eventOf(row))
            },
            onDismiss: { events(.menuDismissed) },
        )
    }
    if let confirm = state.leaveConfirm {
        LeaveSheet(confirm, onAnswer: { leave in events(.leaveAnswered(leave: leave)) })
    }
}

/// The search field follows the tab showing: open on Search (however it was reached), closed
/// otherwise.
@Composable
private func SearchFieldFollowsTab(_ selected: MainTab, tray: TabTrayState) {
    LaunchedEffect(selected) { _ in
        if selected == .search {
            tray.openSearch()
        } else if tray.isSearchActive {
            tray.closeSearch()
        }
    }
}
