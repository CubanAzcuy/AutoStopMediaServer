import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The phone style's room at the top for the shell's avatar, under the status bar.
private let phoneTopRoom: CGFloat = 52

/// Presentational only: the Home tab's content, under the shell's bar. The spotlight row, then a row per shelf; or the grid look's one grid.
@Composable
public func HomeScreen(screen: Screen<HomeState, HomeEvent>) {
    let hazeState = LocalHazeState.current
    let state = screen.state
    let phone = LocalLayoutStyle.current == .phone
    // The centre spotlight card takes focus when it first appears, the first time only: coming back to Home keeps wherever focus was. Only
    // for a remote; a finger or a mouse gives nothing the focus.
    let focusRequester = remember { FocusRequester() }
    let hasRequestedFocus = rememberSaveable { mutableStateOf(false) }
    let remote = LocalInputStyle.current == .remote
    let initialFocus: FocusRequester? = remote && !hasRequestedFocus.value ? focusRequester : nil

    Box(Modifier.empty.fillMaxSize()) {
        switch state.stage {
        case .loading(let message):
            // Its own insets take care of the navigation bar; this clears the tab bar above that.
            ScreenLoading(message, hazeState: hazeState,
                          modifier: phone ? Modifier.empty.padding(bottom: glassTabBarHeight() - navigationBarHeight()) : .empty)
        case .failed(let reason):
            HomeFailure(reason: "Couldn't load Home: \(reason)", onRetry: { screen.eventSink(.retryClicked) })
        case .rows(let spotlight, let shelves):
            if spotlight.isEmpty && shelves.allSatisfy({ $0.cards.isEmpty }) {
                ScreenError("Nothing here yet.")
            } else {
                HomeRows(spotlight: spotlight, shelves: shelves, initialFocus: initialFocus,
                         onInitialFocus: { hasRequestedFocus.value = true }, onClick: { screen.eventSink(.itemClicked($0.id)) })
            }
        case .grid(let cards):
            if cards.isEmpty {
                ScreenError("Nothing to watch right now.")
            } else {
                PosterGrid(cards, onClick: { screen.eventSink(.itemClicked($0.id)) }, contentPadding: gridPadding())
            }
        }
    }
    if let notice = state.notice {
        NoticeSheet(title: "Can't play this now", message: notice, onOk: { screen.eventSink(.noticeClosed) })
    }
    if let timeUp = state.timeUp {
        NoticeSheet(title: "Time's up", message: timeUp, onOk: { screen.eventSink(.timeUpOk) })
    }
}

/// The loaded tab: the spotlight row, then a row per shelf. It scrolls behind the shell's bars.
@Composable
private func HomeRows(spotlight: [ShelfCard], shelves: [HomeShelf], initialFocus: FocusRequester?, onInitialFocus: @escaping () -> Void,
                      onClick: @escaping (ShelfCard) -> Void) {
    let padding = gridPadding()
    LazyColumn(Modifier.empty.fillMaxSize(), contentPadding: EdgeInsets(left: 0, top: padding.top, right: 0, bottom: padding.bottom),
               verticalArrangement: .spacedBy(16)) { list in
        if !spotlight.isEmpty {
            list.item(key: "spotlight", contentType: "spotlight") {
                SpotlightRow(spotlight, onClick: onClick, initialFocus: initialFocus, onInitialFocus: onInitialFocus)
            }
        }
        list.itemsIndexed(shelves, key: { _, shelf in shelf.title }, contentType: { _, _ in "shelf" }) { _, shelf in
            if shelf.key == .continueWatching {
                WideShelf(shelf.title, shelf.cards, onClick: onClick)
            } else {
                PosterShelf(shelf.title, shelf.cards, onClick: onClick)
            }
        }
    }
}

/// Why Home didn't load, and another try.
@Composable
private func HomeFailure(reason: String, onRetry: @escaping () -> Void) {
    let hazeState = LocalHazeState.current
    let retry = remember { FocusRequester() }
    let remote = LocalInputStyle.current == .remote
    Column(Modifier.empty.fillMaxSize(), verticalArrangement: .spacedBy(16, alignment: VAlign.center), horizontalAlignment: .center) {
        ScreenError(reason, modifier: Modifier.empty.height(160))
        HourGlassButton("Retry", hazeState: hazeState, onClick: onRetry, modifier: Modifier.empty.focusRequester(retry))
    }
    LaunchedEffect(remote) { _ in
        if remote { _ = await retry.requestWhenReady() }
    }
}

/// Something to read and accept, then OK. Back and a tap outside are OK too.
@Composable
private func NoticeSheet(title: String, message: String, onOk: @escaping () -> Void) {
    let hazeState = LocalHazeState.current
    HourGlassSheet(onDismiss: onOk, size: .medium) {
        let ink = LocalGlassColors.current.onGlass
        let typography = LocalAppTypography.current
        let ok = remember { FocusRequester() }
        let remote = LocalInputStyle.current == .remote
        BasicText(title, style: typography.headlineSmall.copy(color: ink))
        BasicText(message, style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.85)))
        HourGlassButton("OK", hazeState: hazeState, onClick: onOk, modifier: Modifier.empty.focusRequester(ok))
        LaunchedEffect(remote) { _ in
            if remote { _ = await ok.requestWhenReady() }
        }
    }
}

/// The room to leave so content is clear of the shell's bars at rest and scrolls behind them.
@Composable
private func gridPadding() -> EdgeInsets {
    let side = screenSidePadding()
    if LocalLayoutStyle.current == .phone {
        return EdgeInsets(left: side, top: WindowInsets.statusBars.asPaddingValues().top + phoneTopRoom, right: side,
                          bottom: glassTabBarHeight() + 16)
    }
    return EdgeInsets(left: side, top: tabBarHeight() + 8, right: side, bottom: navigationBarHeight() + 48)
}

@Composable
private func navigationBarHeight() -> CGFloat {
    WindowInsets.navigationBars.asPaddingValues().bottom
}
