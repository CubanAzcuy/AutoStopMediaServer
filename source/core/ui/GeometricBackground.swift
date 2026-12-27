import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A title's colour field: small is enough, it is smooth and drawn stretched.
private let colorFieldWidth = 192
private let colorFieldHeight = 108

/// The drawn scene in `palette`'s colours, filling the screen. It does not follow the title in focus: for screens about a server, not a
/// title. A new palette fades in over the old one.
@Composable
public func GeometricBackground(palette: GeometricPalette = .purple, modifier: Modifier = .empty,
                                content: @escaping (HazeState) -> Void) {
    FocusableSceneBackground(palette: palette, colors: nil, modifier: modifier, content: content)
}

/// The drawn scene until `colors` (a focused title's) are given, then their colour field. It is one `BackgroundImage` whose picture
/// changes, so the screen on top is not rebuilt and keeps its focus.
@Composable
public func FocusableSceneBackground(palette: GeometricPalette, colors: PictureColors?, modifier: Modifier = .empty,
                                     content: @escaping (HazeState) -> Void) {
    let seed = LocalBackgroundSeed.current
    let window = LocalWindowInfo.current.containerSize
    let tall = window.height > window.width
    let scene = remember(seed, palette, tall) { GeometricImages.image(seed: seed, palette: palette, tall: tall) }
    let shown = colors ?? (scene == nil ? palette.colors : nil)
    let field = remember(shown?.grid ?? []) { shown?.colorFieldImage(width: colorFieldWidth, height: colorFieldHeight) }
    if let image = field ?? scene { BackgroundImage(image, modifier: modifier, content: content) }
}

/// Draws the other server's scene ahead of time, so the first swap to it is instant.
@Composable
public func PrepareScene(_ palette: GeometricPalette) {
    let seed = LocalBackgroundSeed.current
    let window = LocalWindowInfo.current.containerSize
    let tall = window.height > window.width
    LaunchedEffect(seed, tall) { _ in _ = GeometricImages.image(seed: seed, palette: palette, tall: tall) }
}
