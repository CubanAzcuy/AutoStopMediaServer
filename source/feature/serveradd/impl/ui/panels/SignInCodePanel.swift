import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The code to approve: Quick Connect on Jellyfin, plex.tv/link for Plex. The presenter polls until
/// it's approved. With an error the code can't be used any more, and a new one can be asked for.
/// `url`, when set, is the page to enter the code on, shown as a QR code.
@Composable
func SignInCodePanel(
    panel: SignInCodePanelState,
    hazeState: HazeState,
    onNewCode: @escaping () -> Void,
) {
    let ink = LocalGlassColors.current.onGlass
    let typography = LocalAppTypography.current
    let television = LocalDeviceKind.current == .tv
    let copier = platformCodeCopier()
    let short = LocalShortWindow.current
    Column(Modifier.empty.fillMaxWidth(), spacing: 16, horizontalAlignment: .center) {
        HourGlassCard(
            hazeState: hazeState,
            modifier: Modifier.empty.fillMaxWidth(),
            horizontalAlignment: .center,
            spacing: television ? 12 : short ? 10 : 16,
        ) {
            BasicText("Quick Pairing:", style: typography.titleLarge.copy(color: ink))
            BasicText(
                panel.serverName,
                style: typography.titleMedium.copy(color: ink, textAlign: .center),
            )
            if let error = panel.error {
                PanelMessage(error, color: HourGlassTextFieldDefaults.errorColor)
            } else if let code = panel.code {
                PanelMessage(instruction(panel.kind))
                if let url = panel.url { QrCode(url, size: television ? 160 : short ? 120 : 180) }
                CodeBoxes(code: code, modifier: copier?.selectable(code) ?? Modifier.empty)
                if let copier {
                    key(code) { CopyCodeButton(code: code, copier: copier, hazeState: hazeState) }
                }
            } else {
                PanelMessage("Getting a code…")
            }
        }
        if panel.error != nil { NewCodeButton(hazeState: hazeState, onClick: onNewCode) }
    }
}

@Composable
private func NewCodeButton(hazeState: HazeState, onClick: @escaping () -> Void) {
    let focus = remember { FocusRequester() }
    InitialFocus(focus)
    HourGlassButton(
        "Get a new code",
        hazeState: hazeState,
        onClick: onClick,
        modifier: panelButton().focusRequester(focus),
    )
}

/// The code in large letters, one character per box.
@Composable
private func CodeBoxes(code: String, modifier: Modifier = .empty) {
    let ink = LocalGlassColors.current.onGlass
    let typography = LocalAppTypography.current
    let style =
        (LocalDeviceKind.current == .tv ? typography.displaySmall : typography.displayMedium)
        .copy(color: ink, fontFamily: .SansSerif)
    Row(modifier, spacing: 8) {
        for (index, character) in code.enumerated() {
            key(index) {
                Box(
                    Modifier.empty.glassInset(shape: .rounded(8))
                        .padding(horizontal: 12, vertical: 6),
                    contentAlignment: .center,
                ) {
                    BasicText(String(character), style: style)
                }
            }
        }
    }
}

/// Where to enter the code.
private func instruction(_ kind: ServerKind) -> String {
    switch kind {
        case .jellyfin: "Enter this code under Quick Connect in Jellyfin, on your phone or computer"
        case .plex: "Enter this code at plex.tv/link, on your phone or computer"
    }
}
