import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// The side panels in the gallery.

private let panelSizes: [(name: String, size: PanelSize)] = [
    ("Small", .small), ("Medium", .medium), ("Large", .large),
    ("ExtraLarge", .extraLarge),
]

/// Which panels are open and how wide they are.
private struct PanelDemoState: Equatable {
    var leftOpen = false
    var rightOpen = false
    var size = 1
}

@Composable
func PanelsDemo(onBack: @escaping () -> Void) {
    let state = remember { mutableStateOf(PanelDemoState()) }
    let panels = state.value
    let size = panelSizes[panels.size]
    BackHandler(enabled: panels.leftOpen || panels.rightOpen) {
        state.value.leftOpen = false
        state.value.rightOpen = false
    }
    DemoScreen(
        .panels,
        onBack: onBack,
        overlay: { hazeState in
            SidePanels(panels, size: size.size, hazeState: hazeState)
        },
    ) { hazeState in
        DemoRow(spacing: 24) {
            HourGlassButton(
                "Left panel",
                hazeState: hazeState,
                onClick: { state.value.leftOpen.toggle() },
            )
            HourGlassButton(
                "Width: \(size.name)",
                hazeState: hazeState,
                onClick: { state.value.size = (state.value.size + 1) % panelSizes.count },
            )
            HourGlassButton(
                "Right panel",
                hazeState: hazeState,
                onClick: { state.value.rightOpen.toggle() },
            )
        }
    }
}

@Composable
private func SidePanels(_ panels: PanelDemoState, size: PanelSize, hazeState: HazeState) {
    Box(Modifier.empty.fillMaxSize()) {
        HourGlassSidePanel(
            visible: panels.leftOpen,
            side: .start,
            hazeState: hazeState,
            modifier: Modifier.empty.align(.centerStart),
            size: size,
        ) { PanelOptions() }
        HourGlassSidePanel(
            visible: panels.rightOpen,
            side: .end,
            hazeState: hazeState,
            modifier: Modifier.empty.align(.centerEnd),
            size: size,
        ) { PanelOptions() }
    }
}

@Composable
private func PanelOptions() {
    let style = LocalAppTypography.current.titleMedium.copy(color: LocalGlassColors.current.onGlass)
    for option in ["Option A", "Option B", "Option C"] {
        key(option) { BasicText(option, style: style) }
    }
}
