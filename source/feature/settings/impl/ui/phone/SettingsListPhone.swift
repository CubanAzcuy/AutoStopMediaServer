import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The settings in the phone style: the rows under a bar with Back.
@Composable
func SettingsListPhone(_ rows: [SettingsRow], hazeState: HazeState, onPick: @escaping (SettingsAction) -> Void, onBack: @escaping () -> Void) {
    Box(Modifier.empty.fillMaxSize()) {
        SettingsRowList(rows, top: glassTopBarHeight(), onPick: onPick)
        GlassTopBar("Settings", hazeState: hazeState, modifier: Modifier.empty.align(.topCenter), start: {
            HourGlassButton("Back", hazeState: hazeState, onClick: onBack)
        })
    }
}
