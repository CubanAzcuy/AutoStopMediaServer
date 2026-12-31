import CorePresenter
import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The widest the panel gets in a tablet's or desktop's window.
private let panelWidth: CGFloat = 560
/// The widest the man on the sofa gets where the panel is under him.
private let centredSofaWidth: CGFloat = 300

/// A tablet or a desktop window: the title, the man on the sofa and the panel in the middle.
@Composable
func CentredPanel(panel: ServerAddPanel, hazeState: HazeState, events: EventSink<ServerAddEvent>) {
    let color = onBackgroundColor()
    Box(Modifier.empty.fillMaxSize().safeDrawingPadding().imePadding(), contentAlignment: .center) {
        Column(Modifier.empty.widthIn(max: panelWidth).fillMaxWidth().verticalScroll(rememberScrollState()).padding(24), spacing: 24,
               horizontalAlignment: .center) {
            PanelTitle(panel) { title in
                BasicText(title, style: LocalAppTypography.current.headlineMedium.copy(color: color, textAlign: .center))
            }
            ManOnSofa(modifier: Modifier.empty.widthIn(max: centredSofaWidth).fillMaxWidth())
            PanelArea(panel: panel, height: nil, hazeState: hazeState, events: events)
            StepDots(count: serverAddSteps, current: panelStep(panel))
        }
    }
}
