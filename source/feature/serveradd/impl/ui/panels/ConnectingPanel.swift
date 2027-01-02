import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Checking the address and starting sign-in. Back cancels. With a `notice` it is over: signed in
/// to `name`, and the notice says what failed.
@Composable
func ConnectingPanel(name: String, hazeState: HazeState, notice: String? = nil) {
    let ink = LocalGlassColors.current.onGlass
    let typography = LocalAppTypography.current
    HourGlassCard(
        hazeState: hazeState,
        modifier: Modifier.empty.fillMaxWidth(),
        horizontalAlignment: .center,
        spacing: 12,
    ) {
        BasicText(
            notice == nil ? "Connecting to" : "Connected to",
            style: typography.titleLarge.copy(color: ink),
        )
        BasicText(name, style: typography.bodySmall.copy(color: ink, textAlign: .center))
        if let notice { PanelMessage(notice) }
    }
}
