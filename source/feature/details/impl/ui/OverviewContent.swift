import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// How much of the width the description takes.
private let descriptionWidth: CGFloat = 0.55

/// The overview low on the left over the backdrop: the TV style, and what every form without its
/// own version draws.
@Composable
func OverviewContent(
    _ info: MovieItemInfo,
    state: TitleOverviewState,
    hazeState: HazeState,
    onEvent: @escaping (TitleOverviewEvent) -> Void,
) {
    let edge = screenSidePadding()
    let bottom = WindowInsets.navigationBars.asPaddingValues().bottom
    let opener = remember { SheetOpener() }
    let description = remember { FocusRequester() }
    ReturnsFocus(opener, open: state.overviewOpen)
    Box(Modifier.empty.fillMaxSize()) {
        TitleBackdrop(info.backdropUrl, modifier: Modifier.empty.align(.topEnd))
        Column(
            Modifier.empty.align(.bottomStart)
                .padding(start: edge, end: edge, bottom: edge + 8 + bottom),
            spacing: 14,
        ) {
            TitleArt(info.title, info.logoUrl)
            // Not focusable here: no breakdown or linking from a sub account.
            FactsRow(info, review: state.review, ownAge: state.ownAge)
            if let overview = info.overview {
                TitleDescription(
                    overview,
                    onShowAll: {
                        opener.opening(description)
                        onEvent(.overviewShown(open: true))
                    },
                    modifier: Modifier.empty.focusRequester(description)
                        .fillMaxWidth(descriptionWidth),
                )
            }
            ActionButtons(
                state.buttons,
                hazeState: hazeState,
                opener: opener,
                onClick: { onEvent(.buttonClicked($0)) },
            )
            TimeNote(state.timeNote)
        }
    }
}
