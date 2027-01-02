import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The lines' width on a TV, as in the Kotlin app.
private let televisionLineWidth: CGFloat = 520
/// The widest the column gets in a tablet's or computer's window.
private let columnWidth: CGFloat = 560

/// The header, then the lines on a glass card, scrolling under Back: the TV style, and what every
/// form without its own version draws.
@Composable
func ParentalPage(state: ParentalState, eventSink: EventSink<ParentalEvent>, hazeState: HazeState) {
    let hint = parentalHint(state)
    let side = screenSidePadding()
    let television = LocalDeviceKind.current == .tv
    HeaderPage(
        parentalTitle,
        hint: hint,
        columnWidth: columnWidth,
        hazeState: hazeState,
        onBack: { eventSink(.backPressed) },
    ) {
        if !state.loading {
            HourGlassCard(
                hazeState: hazeState,
                modifier: television
                    ? Modifier.empty.padding(start: 96, bottom: 24).width(televisionLineWidth + 56)
                    : Modifier.empty.padding(start: side, end: side, bottom: 24).fillMaxWidth(),
                spacing: 10,
                contentPadding: television ? 28 : 12,
            ) {
                ParentalLines(lines: state.lines, eventSink: eventSink)
            }
        }
    }
}
