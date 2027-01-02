import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The top bar demo in the phone style: the phone's own bar over rows that scroll under it.
@Composable
func TopBarDemoBodyPhone(
    state: MutableState<TopBarDemoState>,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
) {
    let bar = state.value
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    let ink = onBackgroundColor()
    let style = LocalAppTypography.current.bodyLarge.copy(color: ink)
    Box(Modifier.empty.fillMaxSize()) {
        Column(
            Modifier.empty.fillMaxSize().verticalScroll(scroll)
                .padding(start: side, top: glassTopBarHeight(), end: side, bottom: 16),
            spacing: 20,
        ) {
            HourGlassButton(
                bar.titleOnScroll ? "Title: on scroll" : "Title: always",
                hazeState: hazeState,
                onClick: { state.value.titleOnScroll.toggle() },
            )
            HourGlassButton(
                bar.showSettings ? "Settings: on" : "Settings: off",
                hazeState: hazeState,
                onClick: { state.value.showSettings.toggle() },
            )
            BasicText("Settings pressed \(bar.settingsClicks)×", style: style)
            for row in 1...30 {
                key(row) { BasicText("Row \(row), to scroll under the bar", style: style) }
            }
        }
        GlassTopBar(
            "Top bar",
            hazeState: hazeState,
            modifier: Modifier.empty.align(.topCenter),
            start: {
                TopBarBackButton(hazeState: hazeState, onClick: onBack)
            },
            end: bar.showSettings
                ? {
                    SettingsAction(
                        hazeState: hazeState,
                        onClick: { state.value.settingsClicks += 1 },
                    )
                } : nil,
            titleOnScroll: bar.titleOnScroll,
        )
    }
}
