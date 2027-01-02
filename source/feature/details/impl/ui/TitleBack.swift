import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The way back over a title's page: a `BackBar`. The TV style, and what every form without its own
/// version draws. Put it both before the content and over it (`beforeContent`): it is drawn at one
/// of the two, before when Back is to be first in the focus order (`backFirst`).
@Composable
func TitleBack(
    hazeState: HazeState,
    beforeContent: Bool,
    backFirst: Bool,
    onBack: @escaping () -> Void,
) {
    if beforeContent == backFirst {
        BackBar(
            hazeState: hazeState,
            onBack: onBack,
            modifier: beforeContent ? Modifier.empty.zIndex(1) : .empty,
        )
    }
}
