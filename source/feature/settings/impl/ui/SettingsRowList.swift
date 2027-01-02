import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The widest the rows get.
private let rowsWidth: CGFloat = 560
private let rowSpacing: CGFloat = 12

/// The rows, `top` under the screen's bar: every form's list.
@Composable
func SettingsRowList(
    _ rows: [SettingsRow],
    top: CGFloat,
    onPick: @escaping (SettingsAction) -> Void,
) {
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    let firstRow = remember { FocusRequester() }
    TopBarFollowsColumn(scroll)
    // The window's whole width scrolls, so the scrollbar is at its edge; the rows stand in the
    // middle.
    Column(Modifier.empty.fillMaxSize().verticalScroll(scroll), horizontalAlignment: .center) {
        Column(
            Modifier.empty
                .widthIn(max: rowsWidth)
                .fillMaxWidth()
                .windowInsetsPadding(WindowInsets.safeDrawing.only(.bottom))
                .padding(start: side, top: top, end: side, bottom: rowSpacing),
            spacing: rowSpacing,
        ) {
            for (index, row) in rows.enumerated() {
                key(row.action) {
                    SettingsLine(
                        row,
                        modifier: index == 0 ? Modifier.empty.focusRequester(firstRow) : .empty,
                        onClick: { onPick(row.action) },
                    )
                }
            }
        }
    }
    // Refused in touch mode, so nothing is lit under a finger.
    LaunchedEffect(runOnce) { _ in _ = await firstRow.requestWhenReady() }
}

@Composable
private func SettingsLine(
    _ row: SettingsRow,
    modifier: Modifier = .empty,
    onClick: @escaping () -> Void,
) {
    let typography = LocalAppTypography.current
    HourGlassRow(onClick: onClick, modifier: modifier.fillMaxWidth()) { ink in
        Column(spacing: 2) {
            BasicText(row.label, style: typography.labelLarge.copy(color: ink))
            if let detail = row.detail {
                BasicText(detail, style: typography.bodySmall.copy(color: ink.copy(alpha: 0.75)))
            }
        }
    }
}
