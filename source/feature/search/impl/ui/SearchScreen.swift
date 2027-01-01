import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let hint = "Type a title"
private let hintWithModel = "Type a title, or describe a movie or show and ask the AI"
/// The phone's field, with the room around it.
private let phoneFieldRoom: CGFloat = 60

/// Presentational only: the Search tab under Main's bar. In the TV style the field is in the tray: results as a shelf under it, the board while
/// it works, or a hint before anything's been asked. In the phone style the field is under the top bar and the results are a grid of three, with
/// what the model guessed over them.
@Composable
public func SearchScreen(screen: Screen<SearchState, SearchEvent>) {
    let hazeState = LocalHazeState.current
    let state = screen.state
    Box(Modifier.empty.fillMaxSize()) {
        if LocalLayoutStyle.current == .phone {
            PhoneSearch(state, hazeState: hazeState, onEvent: { screen.eventSink($0) })
        } else {
            WideSearch(state, hazeState: hazeState, onEvent: { screen.eventSink($0) })
        }
        if let note = state.modelNote {
            ModelNote(note, modifier: Modifier.empty.align(.bottomStart))
        }
    }
    if let notice = state.notice {
        NoticeSheet(title: "Can't play this now", message: notice, onOk: { screen.eventSink(.noticeClosed) })
    }
    TimeUpPopup(state.timeUp, onOk: { screen.eventSink(.timeUpOk) })
}

@Composable
private func WideSearch(_ state: SearchState, hazeState: HazeState, onEvent: @escaping (SearchEvent) -> Void) {
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    TopBarFollowsColumn(scroll)
    Column(Modifier.empty.fillMaxSize().verticalScroll(scroll)
        .padding(top: tabBarHeight() + 8, bottom: WindowInsets.navigationBars.asPaddingValues().bottom + 48), spacing: 8) {
        if let askModel = state.askModel {
            HourGlassButton(askModel, hazeState: hazeState, onClick: { onEvent(.askModelClicked) },
                            modifier: Modifier.empty.padding(start: side))
        }
        if let working = state.working {
            SearchWorking(working, modifier: Modifier.empty.padding(start: side, top: 16))
        } else if let results = state.results {
            if let heard = results.heard { Secondary(heard, modifier: Modifier.empty.padding(horizontal: side)) }
            if let guesses = results.guesses { Secondary(guesses, modifier: Modifier.empty.padding(horizontal: side)) }
            if results.cards.isEmpty {
                Secondary(results.nothingFound, modifier: Modifier.empty.padding(horizontal: side))
            } else {
                // A few results wrap onto lines; a lot make a row.
                MediaShelf(results.heading, results.cards, onClick: { onEvent(.itemClicked($0.id)) })
            }
        } else if let error = state.error {
            ScreenError("Couldn't search: \(error)", modifier: Modifier.empty.fillMaxWidth().height(160))
        } else {
            Box(Modifier.empty.fillMaxWidth().padding(top: 96), contentAlignment: .center) {
                Secondary(state.askModel == nil ? hint : hintWithModel)
            }
        }
    }
}

@Composable
private func PhoneSearch(_ state: SearchState, hazeState: HazeState, onEvent: @escaping (SearchEvent) -> Void) {
    let side = screenSidePadding()
    let top = glassTopBarHeight()
    let padding = EdgeInsets(left: side, top: top + phoneFieldRoom, right: side, bottom: glassTabBarHeight())
    Box(Modifier.empty.fillMaxSize()) {
        if let results = state.results, state.working == nil, !results.cards.isEmpty {
            PosterGrid(results.cards, onClick: { onEvent(.itemClicked($0.id)) }, contentPadding: padding, focusFirst: false, header: {
                PhoneHeading(results, askModel: state.askModel, hazeState: hazeState, onEvent: onEvent)
            })
        } else {
            Column(Modifier.empty.fillMaxSize().padding(start: side, top: top + phoneFieldRoom, end: side), spacing: 10) {
                if let askModel = state.askModel {
                    HourGlassButton(askModel, hazeState: hazeState, onClick: { onEvent(.askModelClicked) })
                }
                if let working = state.working {
                    SearchWorking(working, modifier: Modifier.empty.padding(top: 8))
                } else if let results = state.results {
                    if let heard = results.heard { Secondary(heard) }
                    if let guesses = results.guesses { Secondary(guesses) }
                    Secondary(results.nothingFound)
                } else if let error = state.error {
                    Secondary("Couldn't search: \(error)")
                } else {
                    Secondary(state.askModel == nil ? hint : hintWithModel)
                }
            }
        }
        FindField(value: state.query, onValueChange: { onEvent(.queryChanged($0, submitted: false)) }, placeholder: "Search",
                  hazeState: hazeState, onSubmit: { onEvent(.queryChanged(state.query, submitted: true)) },
                  modifier: Modifier.empty.align(.topCenter).padding(start: side, top: top, end: side))
    }
}

/// Over the phone's grid: what was asked and guessed, then what was searched.
@Composable
private func PhoneHeading(_ results: SearchResults, askModel: String?, hazeState: HazeState, onEvent: @escaping (SearchEvent) -> Void) {
    Column(Modifier.empty.fillMaxWidth(), spacing: 6) {
        if let askModel {
            HourGlassButton(askModel, hazeState: hazeState, onClick: { onEvent(.askModelClicked) })
        }
        if let heard = results.heard { Secondary(heard) }
        if let guesses = results.guesses { Secondary(guesses) }
        OnBackgroundText(results.heading, ink: rememberOnBackgroundColor(), style: LocalAppTypography.current.titleLarge)
    }
}

/// The model's progress, small, at the bottom left.
@Composable
private func ModelNote(_ note: String, modifier: Modifier) {
    let phone = LocalLayoutStyle.current == .phone
    Secondary(note, modifier: modifier.padding(start: screenSidePadding(), bottom: phone ? glassTabBarHeight() : 48))
}

@Composable
private func Secondary(_ text: String, modifier: Modifier = .empty) {
    OnBackgroundText(text, ink: rememberOnBackgroundColor(), style: LocalAppTypography.current.bodyLarge, modifier: modifier, alpha: 0.8)
}
