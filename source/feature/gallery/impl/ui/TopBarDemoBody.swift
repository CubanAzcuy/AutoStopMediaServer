import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let barTabs = ["Home", "Movies", "Shows", "Music"]
private let outline = Shape.rounded(12)

/// The Scaffold with the top bar picked in the demo: the TV style, and what every form without its
/// own version draws.
@Composable
func TopBarDemoBody(
    state: TopBarDemoState,
    update: @escaping Update<TopBarDemoState>,
    hazeState: HazeState,
    onBack: @escaping () -> Void,
) {
    Scaffold(topBar: {
        if state.centered {
            CoreUI.CenterAlignedTopAppBar(
                center: {
                    ToggleGroup(
                        demoToggles(barTabs, selected: state.tab),
                        hazeState: hazeState,
                        onClick: { toggle in update { $0.with { next in next.tab = toggle.key } } },
                    )
                },
                navigationIcon: { GlassBackButton(hazeState: hazeState, onClick: onBack) },
                actions: { TopBarActions(state: state, update: update, hazeState: hazeState) },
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
                actions: { TopBarActions(state: state, update: update, hazeState: hazeState) },
            )
        }
    }) { insets in
        TopBarContent(state: state, update: update, hazeState: hazeState, insets: insets)
    }
}

@Composable
private func TopBarActions(
    state: TopBarDemoState,
    update: @escaping Update<TopBarDemoState>,
    hazeState: HazeState,
) {
    if state.showSettings {
        SettingsAction(
            hazeState: hazeState,
            onClick: { update { $0.with { next in next.settingsClicks += 1 } } },
        )
    }
}

/// The outline shows exactly the area the Scaffold hands to content.
@Composable
private func TopBarContent(
    state: TopBarDemoState,
    update: @escaping Update<TopBarDemoState>,
    hazeState: HazeState,
    insets: EdgeInsets,
) {
    let line = LocalGlassColors.current.onGlass.copy(alpha: 0.35)
    Box(
        Modifier.empty.fillMaxSize().padding(insets).border(1, line, shape: outline),
        contentAlignment: .center,
    ) {
        Column(spacing: 20, horizontalAlignment: .center) {
            DemoRow {
                HourGlassButton(
                    state.centered ? "Title: centred tabs" : "Title: start text",
                    hazeState: hazeState,
                    onClick: { update { $0.with { next in next.centered.toggle() } } },
                )
                HourGlassButton(
                    state.showSettings ? "Settings: on" : "Settings: off",
                    hazeState: hazeState,
                    onClick: { update { $0.with { next in next.showSettings.toggle() } } },
                )
            }
            Readout(
                "Tab: \(barTabs[state.tab])  ·  Settings pressed \(state.settingsClicks)×  ·  "
                    + "bar \(Int(TvSafeArea.top)) + \(Int(TopAppBarDefaults.height))dp"
            )
        }
    }
}
