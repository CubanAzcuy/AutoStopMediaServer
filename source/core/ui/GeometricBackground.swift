import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// A title's colour field: small is enough, it is smooth and drawn stretched.
private let colorFieldWidth = 192
private let colorFieldHeight = 108

/// The drawn scene in `palette`'s colours, filling the screen. It does not follow the title in
/// focus: for screens about a server, not a title. A new palette fades in over the old one.
@Composable
public func GeometricBackground(
    palette: GeometricPalette = .purple,
    modifier: Modifier = .empty,
    content: @escaping (HazeState) -> Void,
) {
    FocusableSceneBackground(palette: palette, colors: nil, modifier: modifier, content: content)
}

/// The drawn scene until `colors` (a focused title's) are given, then their colour field. It is one
/// `BackgroundImage` whose picture changes, so the screen on top is not rebuilt and keeps its
/// focus. Both pictures are made away from the main thread; the one showing stays until the next is
/// ready.
@Composable
public func FocusableSceneBackground(
    palette: GeometricPalette,
    colors: PictureColors?,
    modifier: Modifier = .empty,
    content: @escaping (HazeState) -> Void,
) {
    let seed = LocalBackgroundSeed.current
    let window = LocalWindowInfo.current.containerSize
    let tall = window.height > window.width
    let ready = GeometricImages.ready(seed: seed, palette: palette, tall: tall)
    let drawn = remember { mutableStateOf(ready) }
    let failed = remember(seed, palette, tall) { mutableStateOf(false) }
    LaunchedEffect(seed, palette, tall) { _ in
        let image = await GeometricImages.image(seed: seed, palette: palette, tall: tall)
        if Task.isCancelled { return }
        if let image { drawn.value = image } else { failed.value = true }
    }
    let shown = colors ?? (failed.value ? palette.colors : nil)
    let field = remember { mutableStateOf(ImageBitmap?.none) }
    LaunchedEffect(shown?.grid ?? []) { _ in
        guard let shown else {
            field.value = nil
            let value =
            return value
        }
        let image =
            await Task.detached {
                shown.colorFieldImage(width: colorFieldWidth, height: colorFieldHeight)
            }
            .value
        guard let image else { return }
        _ = await GlassBackground.prepare(image)
        if !Task.isCancelled { field.value = image }
    }
    let scene = failed.value ? nil : ready ?? drawn.value
    if let image = (shown == nil ? nil : field.value) ?? scene {
        BackgroundImage(image, modifier: modifier, content: content)
    }
}

/// Draws the other server's scene ahead of time, so the first swap to it is instant.
@Composable
public func PrepareScene(_ palette: GeometricPalette) {
    let seed = LocalBackgroundSeed.current
    let window = LocalWindowInfo.current.containerSize
    let tall = window.height > window.width
    LaunchedEffect(seed, tall) { _ in
        _ = await GeometricImages.image(seed: seed, palette: palette, tall: tall)
    }
}
