import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The way back over a title's page: the button in the corner, unless the page has its own (`pageHasBack`). The TV style, and what every
/// form without its own version draws. Put it over the content.
@Composable
func TitleBack(hazeState: HazeState, pageHasBack: Bool, onBack: @escaping () -> Void) {
    if !pageHasBack {
        CornerBackButton(hazeState: hazeState, onClick: onBack)
    }
}
