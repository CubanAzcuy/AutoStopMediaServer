import CoreUI
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Who is signed in, where, and what can be done about it. At the side in the TV style, from the bottom in the phone style. Back and a tap
/// outside close it.
@Composable
func AccountSheet(_ account: MainAccount, rows: [AccountMenuRow], onPick: @escaping (AccountMenuRow) -> Void,
                  onDismiss: @escaping () -> Void) {
    HourGlassSheet(onDismiss: onDismiss, size: .medium) {
        let ink = LocalGlassColors.current.onGlass
        let typography = LocalAppTypography.current
        let firstRow = remember { FocusRequester() }
        let remote = LocalInputStyle.current == .remote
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
        LaunchedEffect(remote) { _ in
            if remote { _ = await firstRow.requestWhenReady() }
        }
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
    HourGlassSheet(onDismiss: { onAnswer(false) }, size: .medium) {
        let ink = LocalGlassColors.current.onGlass
        let typography = LocalAppTypography.current
        let stay = remember { FocusRequester() }
        let remote = LocalInputStyle.current == .remote
        BasicText(confirm.title, style: typography.headlineSmall.copy(color: ink))
        BasicText(confirm.message, style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.85)))
        Spacer(Modifier.empty.height(4))
        SheetRow("Keep watching", modifier: Modifier.empty.focusRequester(stay), onClick: { onAnswer(false) })
        SheetRow("Leave", modifier: .empty, onClick: { onAnswer(true) })
        LaunchedEffect(remote) { _ in
            if remote { _ = await stay.requestWhenReady() }
        }
    }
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
