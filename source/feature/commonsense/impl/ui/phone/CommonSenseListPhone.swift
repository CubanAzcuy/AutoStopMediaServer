import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The titles in the phone style: under a bar with Back, the find field and the filter first in the
/// list, the thumb's A–Z rail at the right.
@Composable
func CommonSenseListPhone(
    _ state: CommonSenseState,
    hazeState: HazeState,
    modifier: Modifier = .empty,
    onEvent: @escaping (CommonSenseEvent) -> Void,
) {
    let top = glassTopBarHeight()
    let bottom = WindowInsets.navigationBars.asPaddingValues().bottom + 24
    let listState = rememberLazyListState()
    let jump = remember { mutableStateOf(ListJump()) }
    let first = remember { FocusRequester() }
    FollowsJumps(jump.value, list: listState, first: first, focusesFirst: false)
    ProvideTopBarScroll {
        TopBarFollowsList(listState)
        // The page starts under the platform's bar, where it has one: this takes it back up, so the
        // title stands once.
        Box(modifier.then(underPlatformTopBar()).fillMaxSize()) {
            Box(
                Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)
                    .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))
            ) {
                if !state.loading {
                    PhoneTitles(
                        state,
                        hazeState: hazeState,
                        list: listState,
                        first: first,
                        onEvent: onEvent,
                    )
                    if !state.allTitles.isEmpty {
                        ThumbLetterRail(
                            state.letters,
                            onJump: {
                                jump.value = nextJump($0, in: state, leading: 1, after: jump.value)
                            },
                            modifier: Modifier.empty.align(.centerEnd)
                                .padding(top: top, bottom: bottom),
                        )
                    }
                }
            }
            PhoneBar(
                hazeState: hazeState,
                onEvent: onEvent,
                modifier: Modifier.empty.align(.topCenter),
            )
        }
    }
}

/// The find field and the filter, then the titles, all scrolling.
@Composable
private func PhoneTitles(
    _ state: CommonSenseState,
    hazeState: HazeState,
    list listState: LazyListState,
    first: FocusRequester,
    onEvent: @escaping (CommonSenseEvent) -> Void,
) {
    let side = screenSidePadding()
    let railRoom = state.allTitles.isEmpty ? side : thumbRailWidth + 4
    LazyColumn(
        Modifier.empty.fillMaxSize(),
        state: listState,
        contentPadding: EdgeInsets(
            left: side,
            top: glassTopBarHeight(),
            right: railRoom,
            bottom: WindowInsets.navigationBars.asPaddingValues().bottom + 24,
        ),
        verticalArrangement: .spacedBy(8),
    ) { list in
        list.item(key: "find", contentType: "find") {
            PhoneFind(state, hazeState: hazeState, onEvent: onEvent)
        }
        titleItems(
            list,
            state: state,
            lineModifier: Modifier.empty.fillMaxWidth(),
            first: first,
            onEvent: onEvent,
        )
    }
}

@Composable
private func PhoneFind(
    _ state: CommonSenseState,
    hazeState: HazeState,
    onEvent: @escaping (CommonSenseEvent) -> Void,
) {
    Column(Modifier.empty.fillMaxWidth(), spacing: 10) {
        OnBackgroundText(
            state.notice ?? commonSenseHint,
            ink: rememberOnBackgroundColor(),
            style: LocalAppTypography.current.bodyMedium,
            alpha: 0.8,
        )
        FindField(
            value: state.query,
            onValueChange: { onEvent(.queryChanged($0)) },
            placeholder: "Search titles",
            hazeState: hazeState,
            modifier: Modifier.empty.fillMaxWidth(),
        )
        KindFilter(state.kind, hazeState: hazeState, onEvent: onEvent)
    }
}

@Composable
private func PhoneBar(
    hazeState: HazeState,
    onEvent: @escaping (CommonSenseEvent) -> Void,
    modifier: Modifier = .empty,
) {
    GlassTopBar(
        "Common Sense",
        hazeState: hazeState,
        modifier: modifier,
        start: {
            TopBarBackButton(hazeState: hazeState, onClick: { onEvent(.backPressed) })
        },
    )
}
