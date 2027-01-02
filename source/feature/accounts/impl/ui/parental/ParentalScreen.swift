import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Presentational only: the PIN and sub-account lines, and the sheet for the step showing.
/// `ParentalPage` is the one for the form now (the general one beside this file, the phone's in the
/// folder `phone`; the build writes the chooser).
@Composable  // composelint:ignore ModifierMissing - a whole screen
public func ParentalScreen(screen: Screen<ParentalState, ParentalEvent>) {
    let state = screen.state
    // The sheets are inside the background, so their glass blurs what is on screen.
    GeometricBackground(modifier: underPlatformTopBar()) { hazeState in
        CompositionLocalProvider(LocalHazeState.provides(hazeState)) {
            ParentalPage(state: state, eventSink: screen.eventSink, hazeState: hazeState)
            if let prompt = state.pinPrompt {
                PinSheet(
                    prompt.title,
                    message: prompt.message,
                    onEntered: { screen.eventSink(.pinEntered($0)) },
                    onDismiss: { screen.eventSink(.cancelled) },
                )
            }
            if let name = state.newName {
                NameSheet(name: name, eventSink: screen.eventSink)
            }
            if let picker = state.picker {
                OptionSheet(picker: picker, eventSink: screen.eventSink)
            }
            if let panel = state.traktPanel {
                LinkCodeSheet(
                    title: panel.title,
                    message: panel.message,
                    code: panel.code,
                    url: panel.url,
                    actionLabel: panel.failed ? "Try again" : "Cancel",
                    onAction: { screen.eventSink(.traktPanelAnswered(retry: panel.failed)) },
                    onClose: { screen.eventSink(.traktPanelAnswered(retry: false)) },
                )
            }
        }
    }
}

/// The new sub account's name, then Next (its PIN).
@Composable
private func NameSheet(name: String, eventSink: EventSink<ParentalEvent>) {
    HourGlassSheet(onDismiss: { eventSink(.cancelled) }) {
        let field = remember { FocusRequester() }
        let typography = LocalAppTypography.current
        BasicText(
            "Sub account's name",
            style: typography.headlineSmall.copy(color: LocalGlassColors.current.onGlass),
        )
        Spacer(Modifier.empty.height(16))
        HourGlassTextField(
            value: name,
            onValueChange: { eventSink(.nameChanged($0)) },
            modifier: Modifier.empty.fillMaxWidth().focusRequester(field),
            label: "Name",
            keyboardOptions: KeyboardOptions(imeAction: .next),
            onImeAction: { eventSink(.nameDone) },
        )
        Spacer(Modifier.empty.height(12))
        PlatformButton(
            "Next",
            onClick: { eventSink(.nameDone) },
            modifier: Modifier.empty.fillMaxWidth(),
        ) {
            HourGlassRow(onClick: { eventSink(.nameDone) }, contentAlignment: .center) { rowInk in
                BasicText("Next", style: typography.labelLarge.copy(color: rowInk))
            }
        }
        LaunchedEffect(runOnce) { _ in _ = await field.requestWhenReady() }
    }
}

/// The options to pick from, the current one (if any) ticked and focused.
@Composable
private func OptionSheet(picker: OptionPicker, eventSink: EventSink<ParentalEvent>) {
    HourGlassSheet(onDismiss: { eventSink(.cancelled) }) {
        let focus = remember { FocusRequester() }
        let focusIndex = picker.selected ?? 0
        BasicText(
            picker.title,
            style: LocalAppTypography.current.headlineSmall.copy(
                color: LocalGlassColors.current.onGlass
            ),
        )
        Spacer(Modifier.empty.height(16))
        // Not a lazy list: the sheet itself scrolls, and brings the focused choice into view.
        Column(spacing: 4) {
            for (index, option) in picker.options.enumerated() {
                key(index) {
                    ChoiceLine(
                        name: nil,
                        value: option.label,
                        detail: option.detail,
                        onClick: { eventSink(.optionPicked(index)) },
                        modifier: index == focusIndex
                            ? Modifier.empty.focusRequester(focus) : .empty,
                        picked: index == picker.selected,
                    )
                }
            }
        }
        // For each list of choices.
        LaunchedEffect("\(picker.title) \(picker.options.count)") { _ in
            _ = await focus.requestWhenReady()
        }
    }
}
