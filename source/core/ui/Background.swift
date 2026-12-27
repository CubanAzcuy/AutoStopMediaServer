import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Which of the drawn backgrounds a screen has when no picture is in focus (see `ServerPalette.swift`). `colors`: the smooth field shown
/// if the scene cannot be drawn.
public enum GeometricPalette: Equatable, Hashable, Sendable {
    case purple, plex

    var colors: PictureColors {
        switch self {
        case .purple:
            PictureColors(grid: [0xFF12102B, 0xFF2A1B55, 0xFF4A2A78, 0xFF2B3A80, 0xFF101B3D,
                                 0xFF241650, 0xFF5B2E8C, 0xFF7A3E9D, 0xFF3D4FA8, 0xFF17285A,
                                 0xFF3A1D5E, 0xFF8C3F86, 0xFF5E3C9E, 0xFF2F6F8E, 0xFF1C3F63,
                                 0xFF221445, 0xFF4D2B6E, 0xFF2E2A6A, 0xFF1F4F6B, 0xFF15304A,
                                 0xFF0C0A1E, 0xFF1A1236, 0xFF191A40, 0xFF12253A, 0xFF0A1424])
        case .plex:
            PictureColors(grid: [0xFF141414, 0xFF222222, 0xFF3A2C12, 0xFF222222, 0xFF101010,
                                 0xFF2A2A2A, 0xFF5A430F, 0xFF8A640C, 0xFF3A3226, 0xFF1A1A1A,
                                 0xFF333028, 0xFFB07A0A, 0xFF9A5A10, 0xFF4A3A20, 0xFF222222,
                                 0xFF1E1E1E, 0xFF4A3512, 0xFF5A3A10, 0xFF262626, 0xFF161616,
                                 0xFF080808, 0xFF121212, 0xFF181410, 0xFF101010, 0xFF060606])
        }
    }
}

/// The colour field's size: small is enough, it is smooth and drawn stretched.
private let fieldWidth = 192
private let fieldHeight = 108

/// A full-screen background from any picture, cropped to fill. It isn't blurred: the only blur is in the glass on top. Pass the
/// `HazeState` that `content` gets to that glass.
@Composable
public func BackgroundImage(_ image: ImageBitmap, modifier: Modifier = .empty, content: @escaping (HazeState) -> Void) {
    let hazeState = rememberHazeState()
    ProvideGlassBackground(image) {
        SystemBarInk()
        Box(modifier.fillMaxSize()) {
            // Only the picture is the source; glass is drawn beside it, not inside it. A new picture fades in over the old one.
            Crossfade(image, animationSpec: .tween(durationMillis: 450)) { shown in
                Image(bitmap: shown, contentDescription: nil, modifier: Modifier.empty.fillMaxSize().glassSource(hazeState),
                      contentScale: .crop)
            }
            content(hazeState)
        }
    }
}

/// Light clock and icons in the status bar over a dark background, dark ones over a light one: they would follow the phone's own theme.
@Composable
private func SystemBarInk() {
    #if os(Android)
    let view = LocalView.current
    let dark = LocalGlassColors.current.isDark
    SideEffect { view?.setDarkSystemBarIcons(!dark) }
    #endif
}

/// A soft colour field made from a picture's colours.
@Composable
public func ColorFieldBackground(_ colors: PictureColors, modifier: Modifier = .empty, content: @escaping (HazeState) -> Void) {
    let field = remember(colors.grid) { colors.colorFieldImage(width: fieldWidth, height: fieldHeight) }
    if let field { BackgroundImage(field, modifier: modifier, content: content) }
}

/// The background that follows focus: the palette's picture until a title is in focus, then that title's colour field, and back when the
/// backdrop is cleared. It is one `BackgroundImage` whose picture changes, so the screen on top keeps its focus.
@Composable
public func BackdropBackground(palette: GeometricPalette = .purple, modifier: Modifier = .empty, content: @escaping (HazeState) -> Void) {
    let backdrop = LocalBackdrop.current
    if let backdrop {
        // The focus is read by the flow only, so a move of it recomposes nothing; a newer title cancels the work on an older one.
        LaunchedEffect(ObjectIdentifier(backdrop)) { _ in
            let focused: SnapshotFlow<FocusedItem?> = snapshotFlow { backdrop.focused.value }
            await focused.collectLatest { item in await backdrop.watch(item) }
        }
    }
    FocusableSceneBackground(palette: palette, colors: backdrop?.colors.value, modifier: modifier, content: content)
}
