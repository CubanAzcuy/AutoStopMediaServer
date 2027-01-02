import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Presentational only: the Home tab's content, under the shell's bar. The spotlight row, then a
/// row per shelf; or the grid look's one grid.
@Composable  // composelint:ignore ModifierMissing - a whole screen
public func HomeScreen(screen: Screen<HomeState, HomeEvent>) {
    let hazeState = LocalHazeState.current
    let state = screen.state
    // The centre spotlight card takes focus when it first appears, the first time only: coming back
    // to Home keeps wherever focus was. Only for a remote; a finger or a mouse gives nothing the
    // focus.
    let focusRequester = remember { FocusRequester() }
    let hasRequestedFocus = rememberSaveable { mutableStateOf(false) }
    let remote = LocalInputStyle.current == .remote
    let initialFocus: FocusRequester? = remote && !hasRequestedFocus.value ? focusRequester : nil

    Box(Modifier.empty.fillMaxSize()) {
        switch state.stage {
            case .loading(let message):
                HomeLoading(message, hazeState: hazeState)
            case .failed(let reason):
                HomeFailure(
                    reason: "Couldn't load Home: \(reason)",
                    onRetry: { screen.eventSink(.retryClicked) },
                )
            case .rows(let spotlight, let shelves):
                if spotlight.isEmpty && shelves.allSatisfy({ $0.cards.isEmpty }) {
                    ScreenError("Nothing here yet.")
                } else {
                    HomeRows(
                        spotlight: spotlight,
                        shelves: shelves,
                        initialFocus: initialFocus,
                        onInitialFocus: { hasRequestedFocus.value = true },
                        onClick: { screen.eventSink(.itemClicked($0.id)) },
                    )
                }
            case .grid(let cards):
                HomeGrid(cards, hazeState: hazeState, eventSink: screen.eventSink)
        }
    }
    if let notice = state.notice {
        NoticeSheet(
            title: "Can't play this now",
            message: notice,
            onOk: { screen.eventSink(.noticeClosed) },
        )
    }
    TimeUpPopup(state.timeUp, onOk: { screen.eventSink(.timeUpOk) })
}

/// The loaded tab: the spotlight row, then a row per shelf. It scrolls behind the shell's bars.
@Composable
private func HomeRows(
    spotlight: [ShelfCard],
    shelves: [HomeShelf],
    initialFocus: FocusRequester?,
    onInitialFocus: @escaping () -> Void,
    onClick: @escaping (ShelfCard) -> Void,
) {
    let padding = gridPadding()
    // In the TV style Continue watching is a row of posters like the others, the focused one
    // widening; a phone keeps 16:9 cards.
    let wideResume = LocalLayoutStyle.current == .phone
    let listState = rememberLazyListState()
    TopBarFollowsList(listState)
    CompositionLocalProvider(LocalBringIntoViewSpec.provides(pageBringIntoView())) {
        RestsHoverWhileScrolling(listState, scrolling: { listState.isScrollInProgress }) {
            LazyColumn(
                Modifier.empty.fillMaxSize(),
                state: listState,
                contentPadding: EdgeInsets(
                    left: 0,
                    top: padding.top,
                    right: 0,
                    bottom: padding.bottom,
                ),
                verticalArrangement: .spacedBy(16),
            ) { list in
                if !spotlight.isEmpty {
                    list.item(key: "spotlight", contentType: "spotlight") {
                        SpotlightRow(
                            spotlight,
                            onClick: onClick,
                            initialFocus: initialFocus,
                            onInitialFocus: onInitialFocus,
                        )
                    }
                }
                shelfItems(list, shelves, wideResume: wideResume, onClick: onClick)
            }
        }
    }
}

@MainActor
private func shelfItems(
    _ list: LazyListScope,
    _ shelves: [HomeShelf],
    wideResume: Bool,
    onClick: @escaping (ShelfCard) -> Void,
) {
    list.itemsIndexed(
        shelves,
        key: { _, shelf in shelf.title },
        contentType: { _, _ in "shelf" },
    ) { _, shelf in
        if shelf.key == .continueWatching && wideResume {
            WideShelf(shelf.title, shelf.cards, onClick: onClick)
        } else {
            PosterShelf(shelf.title, shelf.cards, onClick: onClick)
        }
    }
}

@Composable
private func HomeLoading(_ message: LoadingMessage, hazeState: HazeState) {
    // Its own insets take care of the navigation bar; this clears the tab bar above that.
    ScreenLoading(
        message,
        hazeState: hazeState,
        modifier: LocalLayoutStyle.current == .phone
            ? Modifier.empty.padding(bottom: glassTabBarHeight() - navigationBarHeight()) : .empty,
    )
}

/// The grid look: one grid of posters, under a Search button.
@Composable
private func HomeGrid(
    _ cards: [ShelfCard],
    hazeState: HazeState,
    eventSink: EventSink<HomeEvent>,
) {
    if cards.isEmpty {
        ScreenError("Nothing to watch right now.")
    } else {
        PosterGrid(
            cards,
            onClick: { eventSink(.itemClicked($0.id)) },
            contentPadding: gridPadding(),
            header: {
                HourGlassButton(
                    "Search",
                    hazeState: hazeState,
                    onClick: { eventSink(.searchClicked) },
                )
            },
        )
    }
}

/// Why Home didn't load, and another try.
@Composable
private func HomeFailure(reason: String, onRetry: @escaping () -> Void) {
    let hazeState = LocalHazeState.current
    let retry = remember { FocusRequester() }
    let remote = LocalInputStyle.current == .remote
    Column(
        Modifier.empty.fillMaxSize(),
        verticalArrangement: .spacedBy(16, alignment: VAlign.center),
        horizontalAlignment: .center,
    ) {
        ScreenError(reason, modifier: Modifier.empty.height(160))
        HourGlassButton(
            "Retry",
            hazeState: hazeState,
            onClick: onRetry,
            modifier: Modifier.empty.focusRequester(retry),
        )
    }
    LaunchedEffect(remote) { _ in
        if remote { _ = await retry.requestWhenReady() }
    }
}

/// The room to leave so content is clear of the shell's bars at rest and scrolls behind them.
@Composable
private func gridPadding() -> EdgeInsets {
    let side = screenSidePadding()
    if LocalLayoutStyle.current == .phone {
        return EdgeInsets(
            left: side,
            top: glassTopBarHeight(),
            right: side,
            bottom: glassTabBarHeight(),
        )
    }
    return EdgeInsets(
        left: side,
        top: tabBarHeight() + 8,
        right: side,
        bottom: navigationBarHeight() + 48,
    )
}

@Composable
private func navigationBarHeight() -> CGFloat {
    WindowInsets.navigationBars.asPaddingValues().bottom
}
