import CorePresenter
import CoreUI
import CoreUILogic
import FeatureMainApi
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// What every form's list shows when nothing is called what was typed.
@Composable
func LibraryNothingFound(find: String) {
    ScreenError("Nothing called “\(find)”", modifier: Modifier.empty.fillMaxSize())
}
