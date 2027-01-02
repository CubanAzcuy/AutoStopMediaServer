import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The phone's field, with the room around it.
private let phoneFieldRoom: CGFloat = 60

/// The search in the phone style: the field under the top bar, and the results as a grid of three
/// with what the model guessed over them.
@Composable
func SearchBodyPhone(
    _ state: SearchState,
    hazeState: HazeState,
    onEvent: @escaping (SearchEvent) -> Void,
) {
    let side = screenSidePadding()
    let top = glassTopBarHeight()
    let padding = EdgeInsets(
        left: side,
        top: top + phoneFieldRoom,
        right: side,
        bottom: glassTabBarHeight(),
    )
    Box(Modifier.empty.fillMaxSize()) {
        if let results = state.results, state.working == nil, !results.cards.isEmpty {
            PosterGrid(
                results.cards,
                onClick: { onEvent(.itemClicked($0.id)) },
                contentPadding: padding,
                focusFirst: false,
                header: {
                    PhoneHeading(
                        results,
                        askModel: state.askModel,
                        hazeState: hazeState,
                        onEvent: onEvent,
                    )
                },
            )
        } else {
            PhoneSearchStatus(
                state,
                hazeState: hazeState,
                onEvent: onEvent,
                modifier: Modifier.empty.fillMaxSize()
                    .padding(start: side, top: top + phoneFieldRoom, end: side),
            )
        }
        PhoneFind(
            query: state.query,
            hazeState: hazeState,
            onEvent: onEvent,
            modifier: Modifier.empty.align(.topCenter).padding(start: side, top: top, end: side),
        )
    }
}

@Composable
private func PhoneFind(
    query: String,
    hazeState: HazeState,
    onEvent: @escaping (SearchEvent) -> Void,
    modifier: Modifier = .empty,
) {
    FindField(
        value: query,
        onValueChange: { onEvent(.queryChanged($0, submitted: false)) },
        placeholder: "Search",
        hazeState: hazeState,
        modifier: modifier,
        onSubmit: { onEvent(.queryChanged(query, submitted: true)) },
    )
}

/// Without a grid: the model's button, then what is going on.
@Composable
private func PhoneSearchStatus(
    _ state: SearchState,
    hazeState: HazeState,
    onEvent: @escaping (SearchEvent) -> Void,
    modifier: Modifier = .empty,
) {
    Column(modifier, spacing: 10) {
        if let askModel = state.askModel {
            HourGlassButton(askModel, hazeState: hazeState, onClick: { onEvent(.askModelClicked) })
        }
        if let working = state.working {
            SearchWorking(working, modifier: Modifier.empty.padding(top: 8))
        } else if let results = state.results {
            if let heard = results.heard { SecondaryText(heard) }
            if let guesses = results.guesses { SecondaryText(guesses) }
            SecondaryText(results.nothingFound)
        } else if let error = state.error {
            SecondaryText("Couldn't search: \(error)")
        } else {
            SecondaryText(state.askModel == nil ? searchHint : searchHintWithModel)
        }
    }
}

/// Over the phone's grid: what was asked and guessed, then what was searched.
@Composable
private func PhoneHeading(
    _ results: SearchResults,
    askModel: String?,
    hazeState: HazeState,
    onEvent: @escaping (SearchEvent) -> Void,
) {
    Column(Modifier.empty.fillMaxWidth(), spacing: 6) {
        if let askModel {
            HourGlassButton(askModel, hazeState: hazeState, onClick: { onEvent(.askModelClicked) })
        }
        if let heard = results.heard { SecondaryText(heard) }
        if let guesses = results.guesses { SecondaryText(guesses) }
        OnBackgroundText(
            results.heading,
            ink: rememberOnBackgroundColor(),
            style: LocalAppTypography.current.titleLarge,
        )
    }
}
