import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The parental controls in the phone style: the lines scroll under a top bar with Back.
@Composable
func ParentalPagePhone(state: ParentalState, eventSink: EventSink<ParentalEvent>, hazeState: HazeState) {
    let hint = parentalHint(state)
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    let ink = onBackgroundColor()
    let top = glassTopBarHeight()
    Box(Modifier.empty.fillMaxSize()) {
        Column(Modifier.empty
            .fillMaxSize()
            .verticalScroll(scroll)
            .windowInsetsPadding(WindowInsets.safeDrawing.only(.bottom))
            .padding(start: side, top: top, end: side, bottom: 24), spacing: 16) {
            if let hint {
                BasicText(hint, style: LocalAppTypography.current.bodyMedium.copy(color: ink.copy(alpha: 0.75)))
            }
            if !state.loading {
                HourGlassCard(hazeState: hazeState, modifier: Modifier.empty.fillMaxWidth(), spacing: 10, contentPadding: 12) {
                    ParentalLines(lines: state.lines, eventSink: eventSink)
                }
            }
        }
        GlassTopBar(parentalTitle, hazeState: hazeState, modifier: Modifier.empty.align(.topCenter), start: {
            HourGlassButton("Back", hazeState: hazeState, onClick: { eventSink(.backPressed) })
        })
    }
}
