import CorePresenter
import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// TV: the title and the man on the sofa on the left; on the right the panel, with the step dots under it.
@Composable
func TwoHalves(panel: ServerAddPanel, hazeState: HazeState, events: EventSink<ServerAddEvent>) {
    let color = onBackgroundColor()
    let side = screenSidePadding()
    Row(Modifier.empty.fillMaxSize().padding(horizontal: side, vertical: 27), horizontalArrangement: .spacedBy(48),
        verticalAlignment: .center) {
        Column(Modifier.empty.weight(1), horizontalAlignment: .center) {
            PanelTitle(panel) { title in
                BasicText(title, modifier: Modifier.empty.padding(bottom: 48),
                          style: LocalAppTypography.current.displaySmall.copy(color: color, textAlign: .center))
            }
            ManOnSofa(modifier: Modifier.empty.fillMaxWidth())
        }
        Column(Modifier.empty.weight(1).fillMaxHeight(), spacing: 24, horizontalAlignment: .center) {
            BoxWithConstraints(Modifier.empty.weight(1).fillMaxWidth(), contentAlignment: .center) { constraints in
                Column(Modifier.empty.fillMaxWidth().verticalScroll(rememberScrollState()).padding(8), horizontalAlignment: .center) {
                    PanelArea(panel: panel, height: constraints.maxHeight - 16, hazeState: hazeState, events: events)
                }
            }
            StepDots(count: serverAddSteps, current: panelStep(panel))
        }
    }
}
