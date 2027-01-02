import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Presentational only: Sync now, the titles not found, every title; the sheets over them.
/// `CommonSenseList` is the one for the form now (the general one beside this file, the phone's in
/// the folder `phone`; the build writes the chooser).
@Composable
public func CommonSenseScreen(
    screen: Screen<CommonSenseState, CommonSenseEvent>,
    modifier: Modifier = .empty,
) {
    let state = screen.state
    BackHandler { screen.eventSink(.backPressed) }
    GeometricBackground(modifier: modifier, palette: .purple) { hazeState in
        CommonSenseList(state, hazeState: hazeState, onEvent: { screen.eventSink($0) })
    }
    if let sheet = state.titleSheet {
        TitleActionsSheet(sheet, onEvent: { screen.eventSink($0) })
    }
    if let picker = state.agePicker {
        OwnAgeSheet(picker, onEvent: { screen.eventSink($0) })
    }
    if let sheet = state.linkSheet {
        AddressSheet(
            title: sheet.title,
            message: "Find its review on commonsensemedia.org and enter the address.",
            address: sheet.address,
            label: "Review address",
            submitLabel: "Look up",
            notice: sheet.notice,
            onAddressChange: { screen.eventSink(.addressChanged($0)) },
            onSubmit: { screen.eventSink(.lookUpClicked) },
            onDismiss: { screen.eventSink(.sheetClosed) },
        )
    }
}

/// The title, the age in use, and what can be done (each a line; the first focused).
@Composable
private func TitleActionsSheet(_ sheet: TitleSheet, onEvent: @escaping (CommonSenseEvent) -> Void) {
    HourGlassSheet(onDismiss: { onEvent(.sheetClosed) }) {
        let ink = LocalGlassColors.current.onGlass
        let typography = LocalAppTypography.current
        let choices = sheet.actions.map { action in
            PlatformChoice(action.label, action: { onEvent(action.onOk) })
        }
        BasicText(sheet.title, style: typography.headlineSmall.copy(color: ink))
        BasicText(sheet.summary, style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.85)))
        Spacer(Modifier.empty.height(16))
        PlatformSheetRows(choices) { OwnTitleActions(choices) }
    }
}

/// The app's own lines, the first focused for a remote.
@Composable
private func OwnTitleActions(_ choices: [PlatformChoice]) {
    let first = remember { FocusRequester() }
    Column(spacing: 4) {
        for (index, choice) in choices.enumerated() {
            key(choice.label) {
                ChoiceLine(
                    name: nil,
                    value: choice.label,
                    detail: nil,
                    onClick: choice.action,
                    modifier: index == 0 ? Modifier.empty.focusRequester(first) : .empty,
                )
            }
        }
    }
    LaunchedEffect(runOnce) { _ in _ = await first.requestWhenReady() }
}

/// The ages to set by hand, the one set now ticked and focused.
@Composable
private func OwnAgeSheet(_ picker: OwnAgePicker, onEvent: @escaping (CommonSenseEvent) -> Void) {
    HourGlassSheet(onDismiss: { onEvent(.sheetClosed) }) {
        let focus = remember { FocusRequester() }
        BasicText(
            picker.title,
            style: LocalAppTypography.current.headlineSmall.copy(
                color: LocalGlassColors.current.onGlass
            ),
        )
        Spacer(Modifier.empty.height(16))
        let focusAge = picker.selected ?? picker.ages.first
        Column(spacing: 4) {
            for age in picker.ages {
                key(age) {
                    ChoiceLine(
                        name: nil,
                        value: "\(age)+",
                        detail: nil,
                        onClick: { onEvent(.agePicked(age)) },
                        modifier: age == focusAge ? Modifier.empty.focusRequester(focus) : .empty,
                        picked: age == picker.selected,
                    )
                }
            }
        }
        LaunchedEffect(runOnce) { _ in _ = await focus.requestWhenReady() }
    }
}
