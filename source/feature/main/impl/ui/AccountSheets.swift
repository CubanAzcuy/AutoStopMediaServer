import CoreUI
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Who is signed in, where, and what can be done about it. At the side in the TV style, from the
/// bottom in the phone style (on an iPhone, an iPad and a Mac, the system's sheet with its rows).
/// Back and a tap outside close it.
@Composable
func AccountSheet(
    _ account: MainAccount,
    rows: [AccountMenuRow],
    onPick: @escaping (AccountMenuRow) -> Void,
    onDismiss: @escaping () -> Void,
) {
    HourGlassSheet(onDismiss: onDismiss, size: .medium, spacing: 12) {
        let ink = LocalGlassColors.current.onGlass
        let typography = LocalAppTypography.current
        let television = LocalDeviceKind.current == .tv
        let choices = rows.map { row in
            PlatformChoice(
                row.label,
                destructive: row == .signOut,
                detail: detailOf(row, television: television),
                action: { onPick(row) },
            )
        }
        Row(Modifier.empty.fillMaxWidth(), spacing: 14, verticalAlignment: .center) {
            Avatar(userId: account.id, name: account.name, imageUrl: account.pictureUrl, size: 48)
            Column(spacing: 2) {
                BasicText(
                    account.name,
                    style: typography.headlineSmall.copy(color: ink),
                    overflow: .ellipsis,
                    maxLines: 1,
                )
                BasicText(
                    account.serverName,
                    style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.75)),
                    overflow: .ellipsis,
                    maxLines: 2,
                )
            }
        }
        Spacer(Modifier.empty.height(4))
        PlatformSheetRows(choices) { OwnAccountRows(choices) }
    }
}

/// The app's own rows, the first focused for a remote.
@Composable
private func OwnAccountRows(_ choices: [PlatformChoice]) {
    let firstRow = remember { FocusRequester() }
    Column(Modifier.empty.fillMaxWidth(), spacing: 12) {
        for (index, choice) in choices.enumerated() {
            key(choice.label) {
                SheetRow(
                    choice.label,
                    detail: choice.detail,
                    modifier: index == 0 ? Modifier.empty.focusRequester(firstRow) : .empty,
                    onClick: choice.action,
                )
            }
        }
    }
    // Refused in touch mode, so nothing is lit under a finger.
    LaunchedEffect(runOnce) { _ in _ = await firstRow.requestWhenReady() }
}

/// A row's second line; nil: it has none.
private func detailOf(_ row: AccountMenuRow, television: Bool) -> String? {
    switch row {
        case .settings: nil
        case .switchAccount: "Every server and user saved on this \(television ? "TV" : "device")"
        case .signOut: nil
    }
}

/// "Are you sure?" before a timed account leaves: staying comes first, and is what Back does.
@Composable
func LeaveSheet(_ confirm: LeaveConfirm, onAnswer: @escaping (Bool) -> Void) {
    ConfirmSheet(
        title: confirm.title,
        message: confirm.message,
        confirmLabel: "Leave",
        cancelLabel: "Keep watching",
        onConfirm: { onAnswer(true) },
        onDismiss: { onAnswer(false) },
    )
}

@Composable
private func SheetRow(
    _ label: String,
    detail: String? = nil,
    modifier: Modifier = .empty,
    onClick: @escaping () -> Void,
) {
    let typography = LocalAppTypography.current
    HourGlassRow(onClick: onClick, modifier: modifier.fillMaxWidth()) { ink in
        Column(spacing: 2) {
            BasicText(label, style: typography.labelLarge.copy(color: ink))
            if let detail {
                BasicText(detail, style: typography.bodySmall.copy(color: ink.copy(alpha: 0.75)))
            }
        }
    }
}
