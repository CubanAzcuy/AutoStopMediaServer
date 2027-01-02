import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Which of the drawn backgrounds a screen has when no picture is in focus (see
/// `ServerPalette.swift`). `colors`: the smooth field shown if the scene cannot be drawn.
public enum GeometricPalette: Equatable, Hashable, Sendable {
    case purple, plex

    var colors: PictureColors {
        switch self {
            case .purple:
                PictureColors(grid: [
                    0xFF12_102B, 0xFF2A_1B55, 0xFF4A_2A78, 0xFF2B_3A80, 0xFF10_1B3D,
                    0xFF24_1650, 0xFF5B_2E8C, 0xFF7A_3E9D, 0xFF3D_4FA8, 0xFF17_285A,
                    0xFF3A_1D5E, 0xFF8C_3F86, 0xFF5E_3C9E, 0xFF2F_6F8E, 0xFF1C_3F63,
                    0xFF22_1445, 0xFF4D_2B6E, 0xFF2E_2A6A, 0xFF1F_4F6B, 0xFF15_304A,
                    0xFF0C_0A1E, 0xFF1A_1236, 0xFF19_1A40, 0xFF12_253A, 0xFF0A_1424,
                ])
            case .plex:
                PictureColors(grid: [
                    0xFF14_1414, 0xFF22_2222, 0xFF3A_2C12, 0xFF22_2222, 0xFF10_1010,
                    0xFF2A_2A2A, 0xFF5A_430F, 0xFF8A_640C, 0xFF3A_3226, 0xFF1A_1A1A,
                    0xFF33_3028, 0xFFB0_7A0A, 0xFF9A_5A10, 0xFF4A_3A20, 0xFF22_2222,
                    0xFF1E_1E1E, 0xFF4A_3512, 0xFF5A_3A10, 0xFF26_2626, 0xFF16_1616,
                    0xFF08_0808, 0xFF12_1212, 0xFF18_1410, 0xFF10_1010, 0xFF06_0606,
                ])
        }
    }
}

/// The colour field's size: small is enough, it is smooth and drawn stretched.
private let fieldWidth = 192
private let fieldHeight = 108

/// A full-screen background from any picture, cropped to fill. It isn't blurred: the only blur is
/// in the glass on top. Pass the `HazeState` that `content` gets to that glass.
@Composable
public func BackgroundImage(
    _ image: ImageBitmap,
    modifier: Modifier = .empty,
    content: @escaping (HazeState) -> Void,
) {
    let hazeState = rememberHazeState()
    ProvideGlassBackground(image) {
        SystemBarInk()
        Box(modifier.fillMaxSize()) {
            // Only the picture is the source; glass is drawn beside it, not inside it. A new
            // picture fades in over the old one.
            Crossfade(image, animationSpec: .tween(durationMillis: 450)) { shown in
                Image(
                    bitmap: shown,
                    contentDescription: nil,
                    modifier: Modifier.empty.fillMaxSize().glassSource(hazeState),
                    contentScale: .crop,
                )
            }
            content(hazeState)
        }
    }
}

/// Light clock and icons in the status bar over a dark background, dark ones over a light one: they
/// would follow the phone's own theme.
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
public func ColorFieldBackground(
    _ colors: PictureColors,
    modifier: Modifier = .empty,
    content: @escaping (HazeState) -> Void,
) {
    let field = remember(colors.grid) {
        colors.colorFieldImage(width: fieldWidth, height: fieldHeight)
    }
    if let field { BackgroundImage(field, modifier: modifier, content: content) }
}

/// The background that follows focus: the palette's picture until a title is in focus, then that
/// title's colour field, and back when the backdrop is cleared. It is one `BackgroundImage` whose
/// picture changes, so the screen on top keeps its focus.
@Composable
public func BackdropBackground(
    modifier: Modifier = .empty,
    palette: GeometricPalette = .purple,
    content: @escaping (HazeState) -> Void,
) {
    let backdrop = LocalBackdrop.current
    if let backdrop {
        // The focus is read by the flow only, so a move of it recomposes nothing; a newer title
        // cancels the work on an older one.
        LaunchedEffect(ObjectIdentifier(backdrop)) { _ in
            let focused: SnapshotFlow<FocusedItem?> = snapshotFlow { backdrop.focused.value }
            await focused.collectLatest { item in await backdrop.watch(item) }
        }
    }
    FocusableSceneBackground(
        palette: palette,
        colors: backdrop?.colors.value,
        modifier: modifier,
        content: content,
    )
}
