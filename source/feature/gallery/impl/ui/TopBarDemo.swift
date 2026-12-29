import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let barTabs = ["Home", "Movies", "Shows", "Music"]
private let outline = Shape.rounded(12)

/// What the top bar demo has been set to.
private struct TopBarDemoState: Equatable {
    var centered = true
    var showSettings = true
    var tab = 0
    var settingsClicks = 0
    var titleOnScroll = false
}

/// The real Scaffold and top bars, full screen, so their spacing can be checked on the TV. In the phone style, the phone's own bar.
@Composable
func TopBarDemo(onBack: @escaping () -> Void) {
    let state = remember { mutableStateOf(TopBarDemoState()) }
    GeometricBackground(modifier: underPlatformTopBar()) { hazeState in
        if LocalLayoutStyle.current == .phone {
            PhoneTopBarDemo(state: state, hazeState: hazeState, onBack: onBack)
        } else {
            WideTopBarDemo(state: state, hazeState: hazeState, onBack: onBack)
        }
    }
}

@Composable
private func PhoneTopBarDemo(state: MutableState<TopBarDemoState>, hazeState: HazeState, onBack: @escaping () -> Void) {
    let bar = state.value
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    let ink = onBackgroundColor()
    let style = LocalAppTypography.current.bodyLarge.copy(color: ink)
    Box(Modifier.empty.fillMaxSize()) {
        Column(Modifier.empty.fillMaxSize().verticalScroll(scroll)
            .padding(start: side, top: glassTopBarHeight(), end: side, bottom: 16), spacing: 20) {
            HourGlassButton(bar.titleOnScroll ? "Title: on scroll" : "Title: always", hazeState: hazeState,
                            onClick: { state.value.titleOnScroll.toggle() })
            HourGlassButton(bar.showSettings ? "Settings: on" : "Settings: off", hazeState: hazeState,
                            onClick: { state.value.showSettings.toggle() })
            BasicText("Settings pressed \(bar.settingsClicks)×", style: style)
            for row in 1...30 {
                key(row) { BasicText("Row \(row), to scroll under the bar", style: style) }
            }
        }
        GlassTopBar("Top bar", hazeState: hazeState, modifier: Modifier.empty.align(.topCenter), start: {
            HourGlassButton("Back", hazeState: hazeState, onClick: onBack)
        }, end: bar.showSettings ? { SettingsAction(hazeState: hazeState, onClick: { state.value.settingsClicks += 1 }) } : nil,
           titleOnScroll: bar.titleOnScroll)
    }
}

@Composable
private func WideTopBarDemo(state: MutableState<TopBarDemoState>, hazeState: HazeState, onBack: @escaping () -> Void) {
    Scaffold(topBar: {
        if state.value.centered {
            CoreUI.CenterAlignedTopAppBar(center: {
                ToggleGroup(demoToggles(barTabs, selected: state.value.tab), hazeState: hazeState,
                            onClick: { state.value.tab = $0.key })
            }, navigationIcon: { GlassBackButton(hazeState: hazeState, onClick: onBack) },
               actions: { TopBarActions(state: state, hazeState: hazeState) })
        } else {
            CoreUI.TopAppBar(title: {
                BasicText(Demo.topBar.title,
                          style: LocalAppTypography.current.titleLarge.copy(color: LocalGlassColors.current.onGlass))
            }, navigationIcon: { GlassBackButton(hazeState: hazeState, onClick: onBack) },
               actions: { TopBarActions(state: state, hazeState: hazeState) })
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
private func TopBarContent(state: MutableState<TopBarDemoState>, hazeState: HazeState, insets: EdgeInsets) {
    let bar = state.value
    let line = LocalGlassColors.current.onGlass.copy(alpha: 0.35)
    Box(Modifier.empty.fillMaxSize().padding(insets).border(1, line, shape: outline), contentAlignment: .center) {
        Column(spacing: 20, horizontalAlignment: .center) {
            DemoRow {
                HourGlassButton(bar.centered ? "Title: centred tabs" : "Title: start text", hazeState: hazeState,
                                onClick: { state.value.centered.toggle() })
                HourGlassButton(bar.showSettings ? "Settings: on" : "Settings: off", hazeState: hazeState,
                                onClick: { state.value.showSettings.toggle() })
            }
            Readout("Tab: \(barTabs[bar.tab])  ·  Settings pressed \(bar.settingsClicks)×  ·  "
                + "bar \(Int(TvSafeArea.top)) + \(Int(TopAppBarDefaults.height))dp")
        }
    }
}
