import CorePresenter
import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A phone: the title, then the panel and its step dots, scrolling, above the keyboard.
@Composable
func OneColumn(panel: ServerAddPanel, hazeState: HazeState, events: EventSink<ServerAddEvent>) {
    let side = screenSidePadding()
    Column(Modifier.empty.fillMaxSize().safeDrawingPadding().imePadding().verticalScroll(rememberScrollState()), spacing: 24,
           horizontalAlignment: .center) {
        PanelTitle(panel, contentAlignment: .topStart) { title in ScreenHeader(title, modifier: Modifier.empty.fillMaxWidth()) }
        Column(Modifier.empty.fillMaxWidth().padding(start: side, end: side, bottom: 24), spacing: 24, horizontalAlignment: .center) {
            PanelArea(panel: panel, height: nil, hazeState: hazeState, events: events)
            StepDots(count: serverAddSteps, current: panelStep(panel))
        }
    }
}
