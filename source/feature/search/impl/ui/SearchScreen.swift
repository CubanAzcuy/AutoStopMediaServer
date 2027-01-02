import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Presentational only: the Search tab under Main's bar. In the TV style the field is in the tray:
/// results as a shelf under it, the board while it works, or a hint before anything's been asked.
/// In the phone style the field is under the top bar and the results are a grid of three, with what
/// the model guessed over them. `SearchBody` is the one for the form now (the general one beside
/// this file, the phone's in the folder `phone`; the build writes the chooser).
/// composelint:ignore ModifierMissing - a whole screen
@Composable
public func SearchScreen(screen: Screen<SearchState, SearchEvent>) {
    let hazeState = LocalHazeState.current
    let state = screen.state
    Box(Modifier.empty.fillMaxSize()) {
        SearchBody(state, hazeState: hazeState, onEvent: { screen.eventSink($0) })
        if let note = state.modelNote {
            ModelNote(note, modifier: Modifier.empty.align(.bottomStart))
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

/// The model's progress, small, at the bottom left.
@Composable
private func ModelNote(_ note: String, modifier: Modifier = .empty) {
    let phone = LocalLayoutStyle.current == .phone
    SecondaryText(
        note,
        modifier: modifier.padding(
            start: screenSidePadding(),
            bottom: phone ? glassTabBarHeight() : 48,
        ),
    )
}
