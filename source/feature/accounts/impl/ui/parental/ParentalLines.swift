import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

let parentalTitle = "Parental controls"

/// The line under the title: the notice, or whose controls these are, once loaded.
func parentalHint(_ state: ParentalState) -> String? {
    state.notice
        ?? (state.loading
            ? nil : "For \(state.userName). Forgot the PIN? Remove the server and add it again.")
}

/// The lines, the first focused for a remote.
@Composable
func ParentalLines(lines: [ParentalLine], eventSink: EventSink<ParentalEvent>) {
    let typography = LocalAppTypography.current
    let first = remember { FocusRequester() }
    for (index, line) in lines.enumerated() {
        key(line.onOk) {
            HourGlassRow(
                onClick: { eventSink(line.onOk) },
                modifier: index == 0
                    ? Modifier.empty.focusRequester(first).fillMaxWidth()
                    : Modifier.empty.fillMaxWidth(),
                liftedScale: 1.03,
            ) { ink in
                Column(spacing: 4) {
                    BasicText(line.label, style: typography.titleMedium.copy(color: ink))
                    if let detail = line.detail {
                        BasicText(
                            detail,
                            style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.75)),
                        )
                    }
                }
            }
        }
    }
    // Refused in touch mode, so nothing is lit under a finger.
    LaunchedEffect(runOnce) { _ in _ = await first.requestWhenReady() }
}
