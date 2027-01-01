import CorePresenter
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The widest the rows get.
private let rowsWidth: CGFloat = 560
private let rowSpacing: CGFloat = 12

/// Presentational only: the rows in the middle, the first focused for a remote. In the phone style under a top bar with Back.
@Composable
public func SettingsScreen(screen: Screen<SettingsState, SettingsEvent>) {
    let state = screen.state
    GeometricBackground(modifier: underPlatformTopBar()) { hazeState in
        if LocalLayoutStyle.current == .phone {
            ProvideTopBarScroll {
                Box(Modifier.empty.fillMaxSize()) {
                    // What the bar's glass blurs as the rows scroll under it.
                    Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)) {
                        SettingsRows(state.rows, top: glassTopBarHeight(), onPick: { screen.eventSink(.settingPicked($0)) })
                    }
                    GlassTopBar("Settings", hazeState: hazeState, modifier: Modifier.empty.align(.topCenter), start: {
                        TopBarBackButton(hazeState: hazeState, onClick: { screen.eventSink(.backPressed) })
                    })
                }
            }
        } else {
            ProvideTopBarScroll {
                Scaffold(topBar: {
                    Box {
                        if showsBackButton(layout: LocalLayoutStyle.current, input: LocalInputStyle.current) {
                            BarGlass(hazeState: hazeState)
                        }
                        CoreUI.TopAppBar(title: { SettingsTitle() }, navigationIcon: {
                            GlassBackButton(hazeState: hazeState, onClick: { screen.eventSink(.backPressed) })
                        })
                    }
                }) { insets in
                    // What the bar's glass blurs as the rows scroll under it.
                    Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)) {
                        SettingsRows(state.rows, top: insets.top, onPick: { screen.eventSink(.settingPicked($0)) })
                    }
                }
            }
        }
    }
    if let panel = state.traktPanel {
        LinkCodeSheet(title: panel.title, message: panel.message, code: panel.code, url: panel.url,
                      actionLabel: panel.failed ? "Try again" : "Cancel",
                      onAction: { screen.eventSink(.traktPanelAnswered(retry: panel.failed)) },
                      onClose: { screen.eventSink(.traktPanelAnswered(retry: false)) })
    }
    if let confirm = state.unlinkConfirm {
        ConfirmSheet(title: confirm.title, message: confirm.message, confirmLabel: "Unlink", cancelLabel: "Keep linked",
                     onConfirm: { screen.eventSink(.unlinkAnswered(unlink: true)) },
                     onDismiss: { screen.eventSink(.unlinkAnswered(unlink: false)) })
    }
}

@Composable
private func SettingsTitle() {
    BasicText("Settings", style: LocalAppTypography.current.titleLarge.copy(color: LocalGlassColors.current.onGlass))
}

@Composable
private func SettingsRows(_ rows: [SettingsRow], top: CGFloat, onPick: @escaping (SettingsAction) -> Void) {
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    let firstRow = remember { FocusRequester() }
    TopBarFollowsColumn(scroll)
    // The window's whole width scrolls, so the scrollbar is at its edge; the rows stand in the middle.
    Column(Modifier.empty.fillMaxSize().verticalScroll(scroll), horizontalAlignment: .center) {
        Column(Modifier.empty
            .widthIn(max: rowsWidth)
            .fillMaxWidth()
            .windowInsetsPadding(WindowInsets.safeDrawing.only(.bottom))
            .padding(start: side, top: top, end: side, bottom: rowSpacing), spacing: rowSpacing) {
            for (index, row) in rows.enumerated() {
                key(row.action) {
                    SettingsLine(row, modifier: index == 0 ? Modifier.empty.focusRequester(firstRow) : .empty,
                                 onClick: { onPick(row.action) })
                }
            }
        }
    }
    // Refused in touch mode, so nothing is lit under a finger.
    LaunchedEffect(true) { _ in _ = await firstRow.requestWhenReady() }
}

@Composable
private func SettingsLine(_ row: SettingsRow, modifier: Modifier, onClick: @escaping () -> Void) {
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
