import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

func serverLabel(_ kind: ServerKind) -> String {
    switch kind {
    case .jellyfin: "Jellyfin"
    case .plex: "Plex"
    }
}

/// A line of plain text on glass.
@Composable
func PanelMessage(_ text: String, color: Color? = nil) {
    let ink = color ?? LocalGlassColors.current.onGlass
    BasicText(text, style: LocalAppTypography.current.bodyLarge.copy(color: ink, textAlign: .center))
}

/// A panel opens with something focused when a remote or a keyboard moves the app; not under a finger, where focusing a field would bring up
/// the keyboard.
@Composable
func InitialFocus(_ requester: FocusRequester) {
    let style = LocalInputStyle.current
    LaunchedEffect(true) { _ in
        if style != .touch { _ = await requester.requestWhenReady() }
    }
}
