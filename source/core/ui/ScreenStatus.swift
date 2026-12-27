import SwiftMultiplatform
import SwiftMultiplatformRuntime

// What a screen shows before its content: loading, or why it couldn't load. Every screen picks one of three the same way, from its state:
//
//     if let content { Content(content) }
//     else if let error { ScreenError(error) }
//     else if let loading { ScreenLoading(loading, hazeState: hazeState) }
//
// The Kotlin app flips these words on its departure board, which is not ported yet: here they stand on a glass panel.

/// How far the loading panel sits in from the screen's bottom and end edges.
private let loadingInset: CGFloat = 12
/// How long each loading line shows.
private let phraseTime: UInt64 = 2_500_000_000

extension LoadingAccent {
    /// The server's colour.
    public var color: Color {
        switch self {
        case .jellyfin: Color(0xFFAA5CC3)
        case .plex: Color(0xFFE5A00D)
        }
    }
}

/// A screen loading: where it's heading and what it's doing, on glass in the bottom corner.
@Composable
public func ScreenLoading(_ message: LoadingMessage, hazeState: HazeState, modifier: Modifier = .empty) {
    let index = remember(message.destination) { mutableStateOf(0) }
    let colors = LocalGlassColors.current
    let typography = LocalAppTypography.current
    let phrase = message.phrases.isEmpty ? "" : message.phrases[index.value % message.phrases.count]
    LaunchedEffect(message.destination) { _ in
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: phraseTime)
            index.value += 1
        }
    }
    Box(modifier.fillMaxSize().safeDrawingPadding().padding(loadingInset), contentAlignment: .bottomEnd) {
        HourGlassCard(hazeState: hazeState, modifier: Modifier.empty.widthIn(max: 320).fillMaxWidth(), spacing: 6, contentPadding: 16,
                      tint: colors.shade(0.55)) {
            Box(Modifier.empty.width(40).height(4).background(message.accent.color, in: .rounded(2)))
            BasicText(message.destination, style: typography.titleLarge.copy(color: colors.onGlass), maxLines: 1)
            BasicText(phrase, style: typography.bodyMedium.copy(color: colors.onGlass.copy(alpha: 0.75)), maxLines: 2)
        }
    }
}

/// A screen that couldn't load: `message` in the middle, instead of loading forever.
@Composable
public func ScreenError(_ message: String, modifier: Modifier = .empty) {
    let color = onBackgroundColor()
    let padding: CGFloat = LocalWindowClass.current == .compact ? 16 : 48
    Box(modifier.fillMaxSize().padding(padding), contentAlignment: .center) {
        BasicText(message, style: LocalAppTypography.current.headlineSmall.copy(color: color, textAlign: .center))
    }
}
