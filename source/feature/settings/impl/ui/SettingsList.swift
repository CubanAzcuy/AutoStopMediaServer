import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The settings under the top bar: the TV style, and what every form without its own version draws.
@Composable
func SettingsList(
    _ rows: [SettingsRow],
    hazeState: HazeState,
    onPick: @escaping (SettingsAction) -> Void,
    onBack: @escaping () -> Void,
) {
    ProvideTopBarScroll {
        Scaffold(topBar: {
            Box {
                if showsBackButton(
                    layout: LocalLayoutStyle.current,
                    input: LocalInputStyle.current,
                ) {
                    BarGlass(hazeState: hazeState)
                }
                CoreUI.TopAppBar(
                    title: { SettingsTitle() },
                    navigationIcon: {
                        GlassBackButton(hazeState: hazeState, onClick: onBack)
                    },
                )
            }
        }) { insets in
            // What the bar's glass blurs as the rows scroll under it.
            Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)) {
                SettingsRowList(rows, top: insets.top, onPick: onPick)
            }
        }
    }
}

@Composable
private func SettingsTitle() {
    BasicText(
        "Settings",
        style: LocalAppTypography.current.titleLarge.copy(color: LocalGlassColors.current.onGlass),
    )
}
