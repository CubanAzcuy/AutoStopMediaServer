import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The top bar demo in the phone style: the phone's own bar over rows that scroll under it.
@Composable
func TopBarDemoBodyPhone(
    state: TopBarDemoState,
    update: @escaping Update<TopBarDemoState>,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
) {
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
            TopBarChoices(state: state, update: update, hazeState: hazeState)
            BasicText("Settings pressed \(state.settingsClicks)×", style: style)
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
            end: state.showSettings
                ? {
                    SettingsAction(
                        hazeState: hazeState,
                        onClick: { update { $0.with { next in next.settingsClicks += 1 } } },
                    )
                } : nil,
            titleOnScroll: state.titleOnScroll,
        )
    }
}

@Composable
private func TopBarChoices(
    state: TopBarDemoState,
    update: @escaping Update<TopBarDemoState>,
    hazeState: HazeState,
) {
    Column(spacing: 20) {
        HourGlassButton(
            state.titleOnScroll ? "Title: on scroll" : "Title: always",
            hazeState: hazeState,
            onClick: { update { $0.with { next in next.titleOnScroll.toggle() } } },
        )
        HourGlassButton(
            state.showSettings ? "Settings: on" : "Settings: off",
            hazeState: hazeState,
            onClick: { update { $0.with { next in next.showSettings.toggle() } } },
        )
    }
}
