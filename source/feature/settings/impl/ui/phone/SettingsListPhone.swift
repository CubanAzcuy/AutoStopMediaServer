import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The settings in the phone style: the rows under a bar with Back.
@Composable
func SettingsListPhone(
    _ rows: [SettingsRow],
    hazeState: HazeState,
    onPick: @escaping (SettingsAction) -> Void,
    onBack: @escaping () -> Void,
) {
    ProvideTopBarScroll {
        Box(Modifier.empty.fillMaxSize()) {
            // What the bar's glass blurs as the rows scroll under it.
            Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)) {
                SettingsRowList(rows, top: glassTopBarHeight(), onPick: onPick)
            }
            GlassTopBar(
                "Settings",
                hazeState: hazeState,
                modifier: Modifier.empty.align(.topCenter),
                start: {
                    TopBarBackButton(hazeState: hazeState, onClick: onBack)
                },
            )
        }
    }
}
