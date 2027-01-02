import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Presentational only: the rows in the middle, the first focused for a remote. In the phone style
/// under a top bar with Back: `SettingsList` is the one for the form now (the general one beside
/// this file, the phone's in the folder `phone`; the build writes the chooser).
/// composelint:ignore ModifierMissing - a whole screen
@Composable
public func SettingsScreen(screen: Screen<SettingsState, SettingsEvent>) {
    let state = screen.state
    GeometricBackground(modifier: underPlatformTopBar()) { hazeState in
        SettingsList(
            state.rows,
            hazeState: hazeState,
            onPick: { screen.eventSink(.settingPicked($0)) },
            onBack: { screen.eventSink(.backPressed) },
        )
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
    if let confirm = state.unlinkConfirm {
        ConfirmSheet(
            title: confirm.title,
            message: confirm.message,
            confirmLabel: "Unlink",
            cancelLabel: "Keep linked",
            onConfirm: { screen.eventSink(.unlinkAnswered(unlink: true)) },
            onDismiss: { screen.eventSink(.unlinkAnswered(unlink: false)) },
        )
    }
}
