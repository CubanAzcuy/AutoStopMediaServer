import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The overview in the phone style: the same parts down the screen.
@Composable
func OverviewContentPhone(
    _ info: MovieItemInfo,
    state: TitleOverviewState,
    hazeState: HazeState,
    onEvent: @escaping (TitleOverviewEvent) -> Void,
) {
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    TopBarFollowsColumn(scroll)
    Column(Modifier.empty.fillMaxSize().verticalScroll(scroll), spacing: 14) {
        PhoneTitle(info)
        Box(Modifier.empty.padding(horizontal: side)) {
            FactsRow(info, review: state.review, ownAge: state.ownAge)
        }
        Column(Modifier.empty.padding(horizontal: side), spacing: 10) {
            PhoneButtons(
                state.buttons,
                hazeState: hazeState,
                onClick: { onEvent(.buttonClicked($0)) },
            )
            TimeNote(state.timeNote)
        }
        if let overview = info.overview {
            TitleDescription(
                overview,
                onShowAll: { onEvent(.overviewShown(open: true)) },
                modifier: Modifier.empty.padding(horizontal: side - 6).fillMaxWidth(),
            )
        }
        Spacer(Modifier.empty.navigationBarsPadding().height(24))
    }
}
