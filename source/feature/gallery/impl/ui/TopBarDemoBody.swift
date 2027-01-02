import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let barTabs = ["Home", "Movies", "Shows", "Music"]
private let outline = Shape.rounded(12)

/// The Scaffold with the top bar picked in the demo: the TV style, and what every form without its
/// own version draws.
@Composable
func TopBarDemoBody(
    state: MutableState<TopBarDemoState>,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
) {
    Scaffold(topBar: {
        if state.value.centered {
            CoreUI.CenterAlignedTopAppBar(
                center: {
                    ToggleGroup(
                        demoToggles(barTabs, selected: state.value.tab),
                        hazeState: hazeState,
                        onClick: { state.value.tab = $0.key },
                    )
                },
                navigationIcon: { GlassBackButton(hazeState: hazeState, onClick: onBack) },
                actions: { TopBarActions(state: state, hazeState: hazeState) },
            )
        } else {
            CoreUI.TopAppBar(
                title: {
                    BasicText(
                        Demo.topBar.title,
                        style: LocalAppTypography.current.titleLarge.copy(
                            color: LocalGlassColors.current.onGlass
                        ),
                    )
                },
                navigationIcon: { GlassBackButton(hazeState: hazeState, onClick: onBack) },
                actions: { TopBarActions(state: state, hazeState: hazeState) },
            )
        }
    }) { insets in
        TopBarContent(state: state, hazeState: hazeState, insets: insets)
    }
}

@Composable
private func TopBarActions(state: MutableState<TopBarDemoState>, hazeState: HazeState) {
    if state.value.showSettings {
        SettingsAction(hazeState: hazeState, onClick: { state.value.settingsClicks += 1 })
    }
}

/// The outline shows exactly the area the Scaffold hands to content.
@Composable
private func TopBarContent(
    state: MutableState<TopBarDemoState>,
    hazeState: HazeState,
    insets: EdgeInsets,
) {
    let bar = state.value
    let line = LocalGlassColors.current.onGlass.copy(alpha: 0.35)
    Box(
        Modifier.empty.fillMaxSize().padding(insets).border(1, line, shape: outline),
        contentAlignment: .center,
    ) {
        Column(spacing: 20, horizontalAlignment: .center) {
            DemoRow {
                HourGlassButton(
                    bar.centered ? "Title: centred tabs" : "Title: start text",
                    hazeState: hazeState,
                    onClick: { state.value.centered.toggle() },
                )
                HourGlassButton(
                    bar.showSettings ? "Settings: on" : "Settings: off",
                    hazeState: hazeState,
                    onClick: { state.value.showSettings.toggle() },
                )
            }
            Readout(
                "Tab: \(barTabs[bar.tab])  ·  Settings pressed \(bar.settingsClicks)×  ·  "
                    + "bar \(Int(TvSafeArea.top)) + \(Int(TopAppBarDefaults.height))dp"
            )
        }
    }
}
