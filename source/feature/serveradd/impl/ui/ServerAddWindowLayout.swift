import CorePresenter
import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// The panel in a window: beside the heading or under it.

/// The same where the platform puts the panel beside the title in a low window. The whole window
/// scrolls, so there is one scrollbar, at its edge. Its content is composed while measuring, which
/// gives a text field its new text a step late and leaves the cursor behind: only for a platform
/// whose fields keep their own cursor.
@Composable
func WindowPanel(
    panel: ServerAddPanel,
    sitsBeside: @escaping (CGFloat, CGFloat) -> Bool,
    hazeState: HazeState,
    events: EventSink<ServerAddEvent>,
) {
    let scroll = rememberScrollState()
    TopBarFollowsColumn(scroll)
    BoxWithConstraints(Modifier.empty.fillMaxSize().safeDrawingPadding().imePadding()) {
        constraints in
        let beside = sitsBeside(constraints.maxWidth, constraints.maxHeight)
        // Smaller gaps in a low window, so that all of it is in view.
        let short = beside && constraints.maxHeight < 720
        Column(Modifier.empty.fillMaxSize().verticalScroll(scroll)) {
            // In the middle while it fits.
            Box(
                Modifier.empty.fillMaxWidth().heightIn(min: constraints.maxHeight),
                contentAlignment: .center,
            ) {
                if beside {
                    PanelBeside(panel: panel, short: short, hazeState: hazeState, events: events)
                } else {
                    PanelUnder(panel: panel, hazeState: hazeState, events: events)
                }
            }
        }
    }
}

/// The title and the sofa on the left, the panel on the right.
@Composable
private func PanelBeside(
    panel: ServerAddPanel,
    short: Bool,
    hazeState: HazeState,
    events: EventSink<ServerAddEvent>,
) {
    Row(
        Modifier.empty.widthIn(max: 2 * panelWidth).fillMaxWidth()
            .padding(horizontal: 24, vertical: short ? 8 : 24),
        horizontalArrangement: .spacedBy(48),
        verticalAlignment: .center,
    ) {
        Column(Modifier.empty.weight(1), spacing: 24, horizontalAlignment: .center) {
            CentredHeading(panel: panel)
        }
        Column(
            Modifier.empty.weight(1),
            spacing: short ? 12 : 24,
            horizontalAlignment: .center,
        ) {
            CompositionLocalProvider(LocalShortWindow.provides(short)) {
                PanelArea(panel: panel, height: nil, hazeState: hazeState, events: events)
            }
            StepDots(count: serverAddSteps, current: panelStep(panel))
        }
    }
}

@Composable
private func PanelUnder(
    panel: ServerAddPanel,
    hazeState: HazeState,
    events: EventSink<ServerAddEvent>,
) {
    Column(
        Modifier.empty.widthIn(max: panelWidth).fillMaxWidth().padding(24),
        spacing: 24,
        horizontalAlignment: .center,
    ) {
        CentredHeading(panel: panel)
        PanelArea(panel: panel, height: nil, hazeState: hazeState, events: events)
        StepDots(count: serverAddSteps, current: panelStep(panel))
    }
}
