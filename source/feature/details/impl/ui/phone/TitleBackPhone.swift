import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The way back over a title's page in the phone style: the bar at the top with only the back
/// button, always over the content.
@Composable
func TitleBackPhone(
    hazeState: HazeState,
    beforeContent: Bool,
    backFirst: Bool,
    onBack: @escaping () -> Void,
) {
    if !beforeContent {
        PhoneBackBar(
            hazeState: hazeState,
            onBack: onBack,
            modifier: Modifier.empty.align(.topCenter),
        )
    }
}
