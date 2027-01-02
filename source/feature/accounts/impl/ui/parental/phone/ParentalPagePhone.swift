import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The parental controls in the phone style: the lines scroll under a top bar with Back.
@Composable
func ParentalPagePhone(
    state: ParentalState,
    eventSink: EventSink<ParentalEvent>,
    hazeState: HazeState,
) {
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    let top = glassTopBarHeight()
    ProvideTopBarScroll {
        Box(Modifier.empty.fillMaxSize()) {
            TopBarFollowsColumn(scroll)
            PhoneLines(
                state,
                eventSink: eventSink,
                hazeState: hazeState,
                modifier: Modifier.empty
                    .fillMaxSize()
                    .glassSource(hazeState, zIndex: 1)
                    .verticalScroll(scroll)
                    .windowInsetsPadding(WindowInsets.safeDrawing.only(.bottom))
                    .padding(start: side, top: top, end: side, bottom: 24),
            )
            GlassTopBar(
                parentalTitle,
                hazeState: hazeState,
                modifier: Modifier.empty.align(.topCenter),
                start: {
                    TopBarBackButton(hazeState: hazeState, onClick: { eventSink(.backPressed) })
                },
            )
        }
    }
}

/// The hint, then the lines on a glass card.
@Composable
private func PhoneLines(
    _ state: ParentalState,
    eventSink: EventSink<ParentalEvent>,
    hazeState: HazeState,
    modifier: Modifier = .empty,
) {
    let ink = onBackgroundColor()
    Column(modifier, spacing: 16) {
        if let hint = parentalHint(state) {
            BasicText(
                hint,
                style: LocalAppTypography.current.bodyMedium.copy(color: ink.copy(alpha: 0.75)),
            )
        }
        if !state.loading {
            HourGlassCard(
                hazeState: hazeState,
                modifier: Modifier.empty.fillMaxWidth(),
                spacing: 10,
                contentPadding: 12,
            ) {
                ParentalLines(lines: state.lines, eventSink: eventSink)
            }
        }
    }
}
