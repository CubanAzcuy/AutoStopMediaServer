import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let buttonWidth: CGFloat = 200
private let markSize: CGFloat = 28

/// Jellyfin or Plex. Focus calls `onHovered` (for the background), OK `onPicked`. Jellyfin starts
/// focused.
@Composable
func ChooseTypePanel(
    hazeState: HazeState,
    onPicked: @escaping (ServerKind) -> Void,
    onHovered: @escaping (ServerKind) -> Void,
) {
    let jellyfinFocus = remember { FocusRequester() }
    let color = onBackgroundColor()
    InitialFocus(jellyfinFocus)
    Column(spacing: 24, horizontalAlignment: .center) {
        BasicText(
            "Select Server Type:",
            style: LocalAppTypography.current.titleMedium.copy(color: color),
        )
        ServerTypeButton(
            kind: .jellyfin,
            hazeState: hazeState,
            onPicked: onPicked,
            onHovered: onHovered,
            modifier: Modifier.empty.focusRequester(jellyfinFocus),
        )
        ServerTypeButton(
            kind: .plex,
            hazeState: hazeState,
            onPicked: onPicked,
            onHovered: onHovered,
        )
    }
}

@Composable
private func ServerTypeButton(
    kind: ServerKind,
    hazeState: HazeState,
    onPicked: @escaping (ServerKind) -> Void,
    onHovered: @escaping (ServerKind) -> Void,
    modifier: Modifier = .empty,
) {
    HourGlassButton(
        serverLabel(kind),
        hazeState: hazeState,
        onClick: { onPicked(kind) },
        modifier: modifier.width(buttonWidth)
            .onFocusChanged { if $0.isFocused { onHovered(kind) } },
        contentAlignment: .centerStart,
        iconSpacing: 16,
        icon: { ServerTypeMark(kind: kind) },
    )
}

@Composable
private func ServerTypeMark(kind: ServerKind) {
    switch kind {
        case .jellyfin: JellyfinLogo(size: markSize)
        case .plex: PlexLogo(size: markSize)
    }
}
