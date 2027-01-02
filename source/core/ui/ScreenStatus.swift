import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// What a screen shows before its content: loading, or why it couldn't load. Every screen picks one
// of three the same way, from its state:
//
//     if let content { Content(content) }
//     else if let error { ScreenError(error) }
//     else if let loading { ScreenLoading(loading, hazeState: hazeState) }

/// How far the loading board sits in from the screen's bottom and end edges.
private let loadingInset: CGFloat = 12

extension LoadingAccent {
    /// The server's colour.
    public var color: Color {
        switch self {
            case .jellyfin: Color(0xFFAA_5CC3)
            case .plex: Color(0xFFE5_A00D)
        }
    }
}

/// A screen loading: the departure board, glass, in from the bottom-right corner.
@Composable
public func ScreenLoading(
    _ message: LoadingMessage,
    hazeState: HazeState,
    modifier: Modifier = .empty,
) {
    let size: BoardSize = LocalDeviceKind.current == .tv ? .medium : .small
    Box(
        modifier.fillMaxSize().safeDrawingPadding().padding(loadingInset),
        contentAlignment: .bottomEnd,
    ) {
        LoadingBoard(
            destination: message.destination,
            phrases: message.phrases,
            accent: message.accent.color,
            size: size,
            frame: .glass,
            hazeState: hazeState,
        )
    }
}

/// A screen that couldn't load: `message` in the middle, instead of loading forever.
@Composable
public func ScreenError(_ message: String, modifier: Modifier = .empty) {
    let color = onBackgroundColor()
    let padding: CGFloat = LocalWindowClass.current == .compact ? 16 : 48
    Box(modifier.fillMaxSize().padding(padding), contentAlignment: .center) {
        BasicText(
            message,
            style: LocalAppTypography.current.headlineSmall.copy(color: color, textAlign: .center),
        )
    }
}
