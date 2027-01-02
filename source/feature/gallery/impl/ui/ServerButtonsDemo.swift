import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let serverButtonWidth: CGFloat = 220
private let serverIconSize: CGFloat = 28

/// The Jellyfin and Plex icons on glass buttons. Focus picks the background palette: Jellyfin → the
/// default purple, Plex → grey-to-black with Plex's yellow and orange.
@Composable
func ServerButtonsDemo(onBack: @escaping () -> Void) {
    let palette = remember { mutableStateOf(GeometricPalette.purple) }
    // Draw the Plex palette ahead of time, off the main thread, so the first swap is instant.
    PrepareScene(.plex)
    GeometricBackground(modifier: underPlatformTopBar(), palette: palette.value) { hazeState in
        DemoPage(.serverButtons, hazeState: hazeState, onBack: onBack, spacing: 20) {
            // Same width, content on the left: the icons line up in a column.
            HourGlassButton(
                "Jellyfin",
                hazeState: hazeState,
                onClick: { palette.value = .purple },
                modifier: Modifier.empty.width(serverButtonWidth)
                    .onFocusChanged { if $0.isFocused { palette.value = .purple } },
                contentAlignment: .centerStart,
                iconSpacing: 16,
                icon: { JellyfinLogo(size: serverIconSize) },
            )
            HourGlassButton(
                "Plex",
                hazeState: hazeState,
                onClick: { palette.value = .plex },
                modifier: Modifier.empty.width(serverButtonWidth)
                    .onFocusChanged { if $0.isFocused { palette.value = .plex } },
                contentAlignment: .centerStart,
                iconSpacing: 16,
                icon: { PlexLogo(size: serverIconSize) },
            )
        }
    }
}
