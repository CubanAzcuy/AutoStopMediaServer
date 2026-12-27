import CoreUI
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Who is signed in, where, and what can be done about it. At the side in the TV style, from the bottom in the phone style. Back and a tap
/// outside close it.
@Composable
func AccountSheet(_ account: MainAccount, rows: [AccountMenuRow], onPick: @escaping (AccountMenuRow) -> Void,
                  onDismiss: @escaping () -> Void) {
    let television = LocalDeviceKind.current == .tv
    let choices = rows.map { row in
        PlatformChoice(row.label, destructive: row == .signOut, action: { onPick(row) })
    }
    // The system's dialog has one message for all the rows: where the account is, and what a row says about itself.
    let message = ([account.serverName] + rows.compactMap { detailOf($0, television: television) }).joined(separator: "\n")
    PlatformChoiceDialog(title: account.name, message: message, choices: choices, onDismiss: onDismiss) {
        OwnAccountSheet(account, rows: rows, onPick: onPick, onDismiss: onDismiss)
    }
}

@Composable
private func OwnAccountSheet(_ account: MainAccount, rows: [AccountMenuRow], onPick: @escaping (AccountMenuRow) -> Void,
                             onDismiss: @escaping () -> Void) {
    HourGlassSheet(onDismiss: onDismiss, size: .medium, spacing: 12) {
        let ink = LocalGlassColors.current.onGlass
        let typography = LocalAppTypography.current
        let firstRow = remember { FocusRequester() }
        let television = LocalDeviceKind.current == .tv
        Row(Modifier.empty.fillMaxWidth(), spacing: 14, verticalAlignment: .center) {
            Avatar(userId: account.id, name: account.name, imageUrl: account.pictureUrl, size: 48)
            Column(spacing: 2) {
                BasicText(account.name, style: typography.headlineSmall.copy(color: ink), overflow: .ellipsis, maxLines: 1)
                BasicText(account.serverName, style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.75)), overflow: .ellipsis, maxLines: 2)
            }
        }
        Spacer(Modifier.empty.height(4))
        for (index, row) in rows.enumerated() {
            key(row.label) {
                SheetRow(row.label, detail: detailOf(row, television: television),
                         modifier: index == 0 ? Modifier.empty.focusRequester(firstRow) : .empty, onClick: { onPick(row) })
            }
        }
        // Refused in touch mode, so nothing is lit under a finger.
        LaunchedEffect(true) { _ in _ = await firstRow.requestWhenReady() }
    }
}

/// A row's second line; nil: it has none.
private func detailOf(_ row: AccountMenuRow, television: Bool) -> String? {
    switch row {
    case .switchAccount: "Every server and user saved on this \(television ? "TV" : "device")"
    case .signOut: nil
    }
}

/// "Are you sure?" before a timed account leaves: staying comes first, and is what Back does.
@Composable
func LeaveSheet(_ confirm: LeaveConfirm, onAnswer: @escaping (Bool) -> Void) {
    ConfirmSheet(title: confirm.title, message: confirm.message, confirmLabel: "Leave", cancelLabel: "Keep watching",
                 onConfirm: { onAnswer(true) }, onDismiss: { onAnswer(false) })
}

@Composable
private func SheetRow(_ label: String, detail: String? = nil, modifier: Modifier, onClick: @escaping () -> Void) {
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
