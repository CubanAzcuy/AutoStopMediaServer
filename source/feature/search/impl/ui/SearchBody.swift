import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The results as a shelf under the tray's field, the board while it works, or a hint: the TV style, and what every form without its own
/// version draws.
@Composable
func SearchBody(
    _ state: SearchState,
    hazeState: HazeState,
    onEvent: @escaping (SearchEvent) -> Void,
) {
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    TopBarFollowsColumn(scroll)
    RestsHoverWhileScrolling(scroll, scrolling: { scroll.isScrollInProgress }) {
        Column(
            Modifier.empty.fillMaxSize().verticalScroll(scroll)
                .padding(
                    top: tabBarHeight() + 8,
                    bottom: WindowInsets.navigationBars.asPaddingValues().bottom + 48,
                ),
            spacing: 8,
        ) {
            if let askModel = state.askModel {
                HourGlassButton(
                    askModel,
                    hazeState: hazeState,
                    onClick: { onEvent(.askModelClicked) },
                    modifier: Modifier.empty.padding(start: side),
                )
            }
            if let working = state.working {
                SearchWorking(working, modifier: Modifier.empty.padding(start: side, top: 16))
            } else if let results = state.results {
                if let heard = results.heard {
                    SecondaryText(heard, modifier: Modifier.empty.padding(horizontal: side))
                }
                if let guesses = results.guesses {
                    SecondaryText(guesses, modifier: Modifier.empty.padding(horizontal: side))
                }
                if results.cards.isEmpty {
                    SecondaryText(
                        results.nothingFound,
                        modifier: Modifier.empty.padding(horizontal: side),
                    )
                } else {
                    // A few results wrap onto lines; a lot make a row.
                    MediaShelf(
                        results.heading,
                        results.cards,
                        onClick: { onEvent(.itemClicked($0.id)) },
                    )
                }
            } else if let error = state.error {
                ScreenError(
                    "Couldn't search: \(error)",
                    modifier: Modifier.empty.fillMaxWidth().height(160),
                )
            } else {
                Box(Modifier.empty.fillMaxWidth().padding(top: 96), contentAlignment: .center) {
                    SecondaryText(state.askModel == nil ? searchHint : searchHintWithModel)
                }
            }
        }
    }
}
