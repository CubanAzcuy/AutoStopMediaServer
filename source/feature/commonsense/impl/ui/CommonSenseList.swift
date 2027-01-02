import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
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
    onEvent: @escaping (CommonSenseEvent) -> Void,
) {
    let start = LocalDeviceKind.current == .tv ? televisionStartPadding : screenSidePadding()
    let listState = rememberLazyListState()
    let jump = remember { mutableStateOf(ListJump()) }
    let first = remember { FocusRequester() }
    let remote = LocalInputStyle.current == .remote
    let asked = jump.value
    LaunchedEffect(asked) { _ in
        if asked.number > 0 { listState.scrollToItem(asked.index) }
    }
    LaunchedEffect(state.loading) { _ in
        if remote && !state.loading { _ = await first.requestWhenReady() }
    }
    BackBar(
        hazeState: hazeState,
        onBack: { onEvent(.backPressed) },
        modifier: Modifier.empty.zIndex(1),
    )
    Row(Modifier.empty.fillMaxSize().safeDrawingPadding()) {
        Column(Modifier.empty.weight(1)) {
            ScreenHeader(
                "Common Sense",
                hint: state.notice ?? commonSenseHint,
                top: headerTop,
                back: { BackButtonRoom() },
            )
            Row(
                Modifier.empty.padding(start: start, top: 8, end: 24),
                horizontalArrangement: .spacedBy(12),
                verticalAlignment: .center,
            ) {
                FindField(
                    value: state.query,
                    onValueChange: { onEvent(.queryChanged($0)) },
                    placeholder: "Search titles",
                    hazeState: hazeState,
                    modifier: Modifier.empty.width(searchWidth),
                )
                KindFilter(state.kind, hazeState: hazeState, onEvent: onEvent)
            }
            if !state.loading {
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
        }
        // The whole height of the screen, beside everything.
        if !state.allTitles.isEmpty {
            LetterRail(
                state.letters,
                onJump: { index in
                    jump.value = ListJump(
                        index: allTitlesStart(state, leading: 0) + index,
                        number: jump.value.number + 1,
                    )
                },
                modifier: Modifier.empty.padding(top: 24, end: 24, bottom: 24),
            )
        }
    }
}
