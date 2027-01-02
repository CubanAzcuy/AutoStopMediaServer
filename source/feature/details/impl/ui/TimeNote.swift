import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The time note under the buttons, when there is one.
@Composable
func TimeNote(_ note: String?) {
    if let note {
        BasicText(
            note,
            style: LocalAppTypography.current.titleMedium.copy(color: onBackgroundColor()),
        )
    }
}
