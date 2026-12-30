import CorePresenter
import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Stands in until the browser can play: it says why nothing plays and goes back.
@Composable
func PlayerScreen(screen: Screen<PlayerState, PlayerEvent>, onBack: @escaping () -> Void) {
    BackHandler { onBack() }
    GeometricBackground(palette: .purple) { hazeState in
        Column(Modifier.empty.fillMaxSize(), spacing: 24, horizontalAlignment: .center) {
            BasicText(screen.state.error ?? "Playing in a browser is not built yet.",
                      style: LocalAppTypography.current.titleMedium.copy(color: LocalGlassColors.current.onGlass))
            HourGlassButton("Back", hazeState: hazeState, onClick: onBack)
        }
    }
}
