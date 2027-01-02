import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let lineWidth: CGFloat = 720
private let televisionStartPadding: CGFloat = 96
private let searchWidth: CGFloat = 360
/// Above the title: no top bar in the TV style here, so less than a usual screen.
private let headerTop: CGFloat = 32

/// The titles under the header, the A–Z rail the whole height beside them: the TV style, and what
/// every form without its own version draws.
@Composable
func CommonSenseList(
    _ state: CommonSenseState,
    hazeState: HazeState,
    modifier: Modifier = .empty,
    onEvent: @escaping (CommonSenseEvent) -> Void,
) {
    let listState = rememberLazyListState()
    let jump = remember { mutableStateOf(ListJump()) }
    let first = remember { FocusRequester() }
    let remote = LocalInputStyle.current == .remote
    FollowsJumps(jump.value, list: listState, first: first, focusesFirst: remote && !state.loading)
    Box(modifier.fillMaxSize()) {
        BackBar(
            hazeState: hazeState,
            onBack: { onEvent(.backPressed) },
            modifier: Modifier.empty.zIndex(1),
        )
        TitlesBesideRail(
            state,
            hazeState: hazeState,
            list: listState,
            first: first,
            onJump: { jump.value = nextJump($0, in: state, leading: 0, after: jump.value) },
            onEvent: onEvent,
        )
    }
}

/// The header, the find row and the titles, with the A–Z rail the whole height beside them.
@Composable
private func TitlesBesideRail(
    _ state: CommonSenseState,
    hazeState: HazeState,
    list listState: LazyListState,
    first: FocusRequester,
    onJump: @escaping (Int) -> Void,
    onEvent: @escaping (CommonSenseEvent) -> Void,
) {
    let start = LocalDeviceKind.current == .tv ? televisionStartPadding : screenSidePadding()
    Row(Modifier.empty.fillMaxSize().safeDrawingPadding()) {
        Column(Modifier.empty.weight(1)) {
            ScreenHeader(
                "Common Sense",
                hint: state.notice ?? commonSenseHint,
                top: headerTop,
                back: { BackButtonRoom() },
            )
            FindRow(
                state,
                hazeState: hazeState,
                onEvent: onEvent,
                modifier: Modifier.empty.padding(start: start, top: 8, end: 24),
            )
            if !state.loading {
                TitleColumn(state, start: start, list: listState, first: first, onEvent: onEvent)
            }
        }
        // The whole height of the screen, beside everything.
        if !state.allTitles.isEmpty {
            LetterRail(
                state.letters,
                onJump: onJump,
                modifier: Modifier.empty.padding(top: 24, end: 24, bottom: 24),
            )
        }
    }
}

/// Goes where the A–Z rail says, and with a remote starts on the first title once they are loaded.
@Composable
func FollowsJumps(
    _ asked: ListJump,
    list: LazyListState,
    first: FocusRequester,
    focusesFirst: Bool,
) {
    LaunchedEffect(asked) { _ in
        if asked.number > 0 { list.scrollToItem(asked.index) }
    }
    LaunchedEffect(focusesFirst) { _ in
        if focusesFirst { _ = await first.requestWhenReady() }
    }
}

/// The jump to the rail's letter; `leading`: the list's items before the titles' own.
func nextJump(_ index: Int, in state: CommonSenseState, leading: Int, after: ListJump)
    -> ListJump
{
    ListJump(index: allTitlesStart(state, leading: leading) + index, number: after.number + 1)
}

/// The search field and the kind filter.
@Composable
private func FindRow(
    _ state: CommonSenseState,
    hazeState: HazeState,
    onEvent: @escaping (CommonSenseEvent) -> Void,
    modifier: Modifier = .empty,
) {
    Row(modifier, horizontalArrangement: .spacedBy(12), verticalAlignment: .center) {
        FindField(
            value: state.query,
            onValueChange: { onEvent(.queryChanged($0)) },
            placeholder: "Search titles",
            hazeState: hazeState,
            modifier: Modifier.empty.width(searchWidth),
        )
        KindFilter(state.kind, hazeState: hazeState, onEvent: onEvent)
    }
}

@Composable
private func TitleColumn(
    _ state: CommonSenseState,
    start: CGFloat,
    list listState: LazyListState,
    first: FocusRequester,
    onEvent: @escaping (CommonSenseEvent) -> Void,
) {
    LazyColumn(
        Modifier.empty.fillMaxSize(),
        state: listState,
        contentPadding: EdgeInsets(left: start, top: 8, right: 24, bottom: 48),
        verticalArrangement: .spacedBy(8),
    ) { list in
        titleItems(
            list,
            state: state,
            lineModifier: Modifier.empty.width(lineWidth),
            first: first,
            onEvent: onEvent,
        )
    }
}
