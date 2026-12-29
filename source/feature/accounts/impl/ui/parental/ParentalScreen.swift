import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The lines' width on a TV, as in the Kotlin app.
private let televisionLineWidth: CGFloat = 520
/// The widest the column gets in a tablet's or computer's window.
private let columnWidth: CGFloat = 560
private let title = "Parental controls"

/// Presentational only: the PIN and sub-account lines, and the sheet for the step showing.
@Composable
public func ParentalScreen(screen: Screen<ParentalState, ParentalEvent>) {
    let state = screen.state
    // The sheets are inside the background, so their glass blurs what is on screen.
    GeometricBackground(modifier: underPlatformTopBar()) { hazeState in
        CompositionLocalProvider(LocalHazeState.provides(hazeState)) {
            ParentalPage(state: state, eventSink: screen.eventSink, hazeState: hazeState)
            if let prompt = state.pinPrompt {
                PinSheet(prompt.title, message: prompt.message, onEntered: { screen.eventSink(.pinEntered($0)) },
                         onDismiss: { screen.eventSink(.cancelled) })
            }
            if let name = state.newName {
                NameSheet(name: name, eventSink: screen.eventSink)
            }
            if let picker = state.picker {
                OptionSheet(picker: picker, eventSink: screen.eventSink)
            }
            if let panel = state.traktPanel {
                LinkCodeSheet(title: panel.title, message: panel.message, code: panel.code, url: panel.url,
                              actionLabel: panel.failed ? "Try again" : "Cancel",
                              onAction: { screen.eventSink(.traktPanelAnswered(retry: panel.failed)) },
                              onClose: { screen.eventSink(.traktPanelAnswered(retry: false)) })
            }
        }
    }
}

/// Phone style: the lines scroll under a top bar with Back. TV style: the header, then the lines on a glass card.
@Composable
private func ParentalPage(state: ParentalState, eventSink: EventSink<ParentalEvent>, hazeState: HazeState) {
    let hint = state.notice ?? (state.loading ? nil : "For \(state.userName). Forgot the PIN? Remove the server and add it again.")
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    if LocalLayoutStyle.current == .phone {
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
            GlassTopBar(title, hazeState: hazeState, modifier: Modifier.empty.align(.topCenter), start: {
                HourGlassButton("Back", hazeState: hazeState, onClick: { eventSink(.backPressed) })
            })
        }
    } else {
        let television = LocalDeviceKind.current == .tv
        Box(Modifier.empty.fillMaxSize().safeDrawingPadding().verticalScroll(scroll),
            contentAlignment: television ? .topStart : .topCenter) {
            Column(television ? Modifier.empty : Modifier.empty.widthIn(max: columnWidth + side * 2).fillMaxWidth(), spacing: 24) {
                ScreenHeader(title, hint: hint, back: {
                    GlassBackButton(hazeState: hazeState, onClick: { eventSink(.backPressed) })
                })
                if !state.loading {
                    HourGlassCard(hazeState: hazeState,
                                  modifier: television
                                    ? Modifier.empty.padding(start: 96, bottom: 24).width(televisionLineWidth + 56)
                                    : Modifier.empty.padding(start: side, end: side, bottom: 24).fillMaxWidth(),
                                  spacing: 10, contentPadding: television ? 28 : 12) {
                        ParentalLines(lines: state.lines, eventSink: eventSink)
                    }
                }
            }
        }
    }
}

/// The lines, the first focused for a remote.
@Composable
private func ParentalLines(lines: [ParentalLine], eventSink: EventSink<ParentalEvent>) {
    let typography = LocalAppTypography.current
    let first = remember { FocusRequester() }
    for (index, line) in lines.enumerated() {
        key(line.onOk) {
            HourGlassRow(onClick: { eventSink(line.onOk) },
                         modifier: index == 0 ? Modifier.empty.focusRequester(first).fillMaxWidth() : Modifier.empty.fillMaxWidth(),
                         liftedScale: 1.03) { ink in
                Column(spacing: 4) {
                    BasicText(line.label, style: typography.titleMedium.copy(color: ink))
                    if let detail = line.detail {
                        BasicText(detail, style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.75)))
                    }
                }
            }
        }
    }
    // Refused in touch mode, so nothing is lit under a finger.
    LaunchedEffect(true) { _ in _ = await first.requestWhenReady() }
}

/// The new sub account's name, then Next (its PIN).
@Composable
private func NameSheet(name: String, eventSink: EventSink<ParentalEvent>) {
    HourGlassSheet(onDismiss: { eventSink(.cancelled) }) {
        let field = remember { FocusRequester() }
        let typography = LocalAppTypography.current
        BasicText("Sub account's name", style: typography.headlineSmall.copy(color: LocalGlassColors.current.onGlass))
        Spacer(Modifier.empty.height(16))
        HourGlassTextField(value: name, onValueChange: { eventSink(.nameChanged($0)) },
                           modifier: Modifier.empty.fillMaxWidth().focusRequester(field), label: "Name",
                           keyboardOptions: KeyboardOptions(imeAction: .next), onImeAction: { eventSink(.nameDone) })
        Spacer(Modifier.empty.height(12))
        PlatformButton("Next", onClick: { eventSink(.nameDone) }, modifier: Modifier.empty.fillMaxWidth()) {
            HourGlassRow(onClick: { eventSink(.nameDone) }, contentAlignment: .center) { rowInk in
                BasicText("Next", style: typography.labelLarge.copy(color: rowInk))
            }
        }
        LaunchedEffect(true) { _ in _ = await field.requestWhenReady() }
    }
}

/// The options to pick from, the current one (if any) ticked and focused.
@Composable
private func OptionSheet(picker: OptionPicker, eventSink: EventSink<ParentalEvent>) {
    HourGlassSheet(onDismiss: { eventSink(.cancelled) }) {
        let focus = remember { FocusRequester() }
        let focusIndex = picker.selected ?? 0
        BasicText(picker.title, style: LocalAppTypography.current.headlineSmall.copy(color: LocalGlassColors.current.onGlass))
        Spacer(Modifier.empty.height(16))
        // Not a lazy list: the sheet itself scrolls, and brings the focused choice into view.
        Column(spacing: 4) {
            for (index, option) in picker.options.enumerated() {
                key(index) {
                    ChoiceLine(name: nil, value: option.label, detail: option.detail, onClick: { eventSink(.optionPicked(index)) },
                               modifier: index == focusIndex ? Modifier.empty.focusRequester(focus) : .empty,
                               picked: index == picker.selected)
                }
            }
        }
        // For each list of choices.
        LaunchedEffect("\(picker.title) \(picker.options.count)") { _ in _ = await focus.requestWhenReady() }
    }
}
