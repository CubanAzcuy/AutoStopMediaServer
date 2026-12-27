import CorePresenter
import CoreUI
import CoreUILogic
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The phone style's room at the top for the shell's avatar, under the status bar.
private let phoneTopRoom: CGFloat = 52
/// The A–Z rail: its 27 spots' height, and the room it takes at the end of the grid.
private let railHeight: CGFloat = 27 * 16
private let railRoom: CGFloat = 44

/// Presentational only: the Movies or the Shows tab's content, under the shell's bar. A poster grid, with the A–Z rail in the TV style.
@Composable
public func LibraryScreen(screen: Screen<LibraryState, LibraryEvent>, type: LibraryType) {
    let hazeState = LocalHazeState.current
    let phone = LocalLayoutStyle.current == .phone
    Box(Modifier.empty.fillMaxSize()) {
        switch screen.state.stage {
        case .loading(let message):
            // Its own insets take care of the navigation bar; this clears the tab bar above that.
            ScreenLoading(message, hazeState: hazeState,
                          modifier: phone ? Modifier.empty.padding(bottom: glassTabBarHeight() - navigationBarHeight()) : .empty)
        case .failed(let reason):
            LibraryFailure(reason: "Couldn't load \(nameOf(type)): \(reason)", onRetry: { screen.eventSink(.retryClicked) })
        case .loaded(let cards, let letters):
            if cards.isEmpty {
                ScreenError("No \(nameOf(type).lowercased()) here yet.")
            } else {
                LibraryGrid(cards: cards, letters: letters, onClick: { screen.eventSink(.itemClicked($0.id)) })
            }
        }
    }
}

private func nameOf(_ type: LibraryType) -> String {
    switch type {
    case .movies: "Movies"
    case .shows: "Shows"
    }
}

/// The titles, scrolling behind the shell's bars. The rail is left out in the phone style (no width to spare beside 3 columns) and in a
/// window too low to hold all its letters.
@Composable
private func LibraryGrid(cards: [ShelfCard], letters: LetterIndex, onClick: @escaping (ShelfCard) -> Void) {
    let phone = LocalLayoutStyle.current == .phone
    let side = screenSidePadding()
    let top: CGFloat = phone ? WindowInsets.statusBars.asPaddingValues().top + phoneTopRoom : tabBarHeight() + 8
    let bottom: CGFloat = phone ? glassTabBarHeight() + 16 : navigationBarHeight() + 48
    let windowHeight = LocalWindowInfo.current.containerSize.height
    let rail = !phone && windowHeight - top - navigationBarHeight() >= railHeight
    let gridState = rememberLazyGridState()
    Box(Modifier.empty.fillMaxSize()) {
        // Focus stays on the tray when the tab is picked there, so the grid doesn't take it.
        PosterGrid(cards, onClick: onClick,
                   contentPadding: EdgeInsets(left: side, top: top, right: rail ? max(side, railRoom) : side, bottom: bottom),
                   focusFirst: false, state: gridState)
        if rail {
            LetterRail(letters, onJump: { index in gridState.scrollToItem(index) },
                       modifier: Modifier.empty.align(.centerEnd).padding(top: top, end: 10))
        }
    }
}

/// Why the titles didn't load, and another try.
@Composable
private func LibraryFailure(reason: String, onRetry: @escaping () -> Void) {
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

@Composable
private func navigationBarHeight() -> CGFloat {
    WindowInsets.navigationBars.asPaddingValues().bottom
}
