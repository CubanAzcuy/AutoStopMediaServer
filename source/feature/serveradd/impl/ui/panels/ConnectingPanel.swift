import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Checking the address and starting sign-in. Back cancels.
@Composable
func ConnectingPanel(name: String, hazeState: HazeState) {
    let ink = LocalGlassColors.current.onGlass
    let typography = LocalAppTypography.current
    HourGlassCard(hazeState: hazeState, modifier: Modifier.empty.fillMaxWidth(), horizontalAlignment: .center, spacing: 12) {
        BasicText("Connecting to", style: typography.titleLarge.copy(color: ink))
        BasicText(name, style: typography.bodyMedium.copy(color: ink, textAlign: .center))
    }
}
