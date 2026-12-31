import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The settings under the top bar: the TV style, and what every form without its own version draws.
@Composable
func SettingsList(_ rows: [SettingsRow], hazeState: HazeState, onPick: @escaping (SettingsAction) -> Void, onBack: @escaping () -> Void) {
    Scaffold(topBar: {
        CoreUI.TopAppBar(title: { SettingsTitle() }, navigationIcon: {
            GlassBackButton(hazeState: hazeState, onClick: onBack)
        })
    }) { insets in
        SettingsRowList(rows, top: insets.top, onPick: onPick)
    }
}

@Composable
private func SettingsTitle() {
    BasicText("Settings", style: LocalAppTypography.current.titleLarge.copy(color: LocalGlassColors.current.onGlass))
}
