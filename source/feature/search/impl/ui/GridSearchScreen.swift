import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The Back button and the space after it.
private let backRoom: CGFloat = 52

/// Presentational only: the grid look's search. The field at the top (open), then what matches as
/// the same posters as Home, or a line saying why there are none. Focus stays in the field while
/// results come in; Down reaches them. The phone style has a bar with a way back; the TV style
/// worked by touch or a mouse has its posters scroll under the field and Back
/// (`PointerGridSearch`).
@Composable
public func GridSearchScreen(screen: Screen<GridSearchState, GridSearchEvent>) {
    let hazeState = LocalHazeState.current
    let state = screen.state
    if showsBackButton(layout: LocalLayoutStyle.current, input: LocalInputStyle.current) {
        PointerGridSearch(state, hazeState: hazeState, onEvent: { screen.eventSink($0) })
    } else {
        StackedGridSearch(state, hazeState: hazeState, onEvent: { screen.eventSink($0) })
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

/// The field, and under it the posters: a phone, or a remote.
@Composable
private func StackedGridSearch(
    _ state: GridSearchState,
    hazeState: HazeState,
    onEvent: @escaping (GridSearchEvent) -> Void,
) {
    let phone = LocalLayoutStyle.current == .phone
    // On a Mac the field stands on the line of the window's buttons.
    let line = phone ? nil : windowButtonsLine()
    let top =
        phone
        ? glassTopBarHeight()
        : line != nil
            ? 0 : max(32 + WindowInsets.statusBars.asPaddingValues().top, windowButtonsInset().top)
    // The phone's page starts under the platform's bar, where it has one: this takes it back up, so
    // the title stands once.
    ProvideTopBarScroll {
        Box(underPlatformTopBar().fillMaxSize()) {
            Box(
                Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)
                    .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))
            ) {
                Column(Modifier.empty.fillMaxSize().padding(top: top), spacing: 16) {
                    SearchRow(
                        state,
                        hazeState: hazeState,
                        line: line,
                        padding: 0,
                        onEvent: onEvent,
                    )
                    SearchFound(state, top: 0, onEvent: onEvent)
                }
            }
            if phone {
                GlassTopBar(
                    "Search",
                    hazeState: hazeState,
                    modifier: Modifier.empty.align(.topCenter),
                    start: {
                        TopBarBackButton(hazeState: hazeState, onClick: { onEvent(.backClicked) })
                    },
                )
            }
        }
    }
}

/// The posters fill the window and scroll under the field and Back, which stand on a bar's glass.
@Composable
private func PointerGridSearch(
    _ state: GridSearchState,
    hazeState: HazeState,
    onEvent: @escaping (GridSearchEvent) -> Void,
) {
    let line = windowButtonsLine()
    let top =
        line != nil
        ? 0 : max(32 + WindowInsets.statusBars.asPaddingValues().top, windowButtonsInset().top)
    // The field's row, and the space under it.
    let below = top + (line ?? searchDefaultHeight) + 16
    ProvideTopBarScroll {
        Box(Modifier.empty.fillMaxSize()) {
            // Composed first, for the focus order: Back, the field, the posters.
            BackBar(
                hazeState: hazeState,
                onBack: { onEvent(.backClicked) },
                modifier: Modifier.empty.zIndex(1),
                glassHeight: line ?? below - 8,
            ) {
                Box(
                    Modifier.empty.fillMaxWidth()
                        .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))
                        .padding(top: top)
                ) {
                    // Room beside the field for Back; on a Mac it is far enough to the left.
                    SearchRow(
                        state,
                        hazeState: hazeState,
                        line: line,
                        padding: line == nil ? backRoom : 0,
                        onEvent: onEvent,
                    )
                }
            }
            Box(
                Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)
                    .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))
            ) {
                Column(Modifier.empty.fillMaxSize()) {
                    SearchFound(state, top: below, onEvent: onEvent)
                }
            }
        }
    }
}

/// The field in the middle; on a Mac (`line`) in the middle of the line of the window's buttons.
@Composable
private func SearchRow(
    _ state: GridSearchState,
    hazeState: HazeState,
    line: CGFloat?,
    padding: CGFloat,
    onEvent: @escaping (GridSearchEvent) -> Void,
) {
    let phone = LocalLayoutStyle.current == .phone
    let side = screenSidePadding()
    Box(
        Modifier.empty.fillMaxWidth().padding(horizontal: side)
            .then(line.map { Modifier.empty.height($0) } ?? .empty),
        contentAlignment: .center,
    ) {
        HourGlassSearchField(
            hazeState: hazeState,
            query: state.query,
            onQueryChange: { onEvent(.queryChanged($0)) },
            modifier: Modifier.empty.padding(horizontal: padding),
            onSubmit: { onEvent(.queryChanged($0)) },
            startExpanded: true,
            expandedWidth: phone ? nil : searchDefaultWidth,
            showsMic: false,
        )
    }
}

/// The posters, or why there are none, `top` below where it is put.
@Composable
private func SearchFound(
    _ state: GridSearchState,
    top: CGFloat,
    onEvent: @escaping (GridSearchEvent) -> Void,
) {
    let side = screenSidePadding()
    let bottom = WindowInsets.navigationBars.asPaddingValues().bottom + 48
    if let message = state.message {
        Box(
            Modifier.empty.fillMaxWidth().padding(start: side, top: top + 48, end: side),
            contentAlignment: .topCenter,
        ) {
            BasicText(
                message,
                style: LocalAppTypography.current.titleMedium.copy(color: onBackgroundColor()),
            )
        }
    } else if let results = state.results {
        PosterGrid(
            results,
            onClick: { onEvent(.play($0.id)) },
            contentPadding: EdgeInsets(left: side, top: top + 8, right: side, bottom: bottom),
            focusFirst: false,
        )
    }
}
