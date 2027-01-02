import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// A glass layer over the whole screen, blurring the background, with `content` on top. Glass in
/// `content` sits on this layer: pass the `HazeState` it receives to that glass.
@Composable
public func FullScreenGlass(
    _ hazeState: HazeState,
    blurRadius: CGFloat,
    tint: Color,
    modifier: Modifier = .empty,
    content: @escaping (HazeState) -> Void,
) {
    let layerState = rememberHazeState()
    let background = LocalGlassBackground.current
    Box(modifier.fillMaxSize()) {
        Box(
            Modifier.empty.fillMaxSize().glassSource(layerState)
                .hourGlass(hazeState, shape: .rectangle, tint: tint, blurRadius: blurRadius)
        )
        if liveGlassSupported {
            content(layerState)
        } else {
            // Without live blur, the picture glass in `content` sees is the blurred one. It is made
            // from the small copy glass keeps, so blurring here is quick.
            let blurred = remember(
                background.map { ObjectIdentifier($0).hashValue } ?? 0,
                blurRadius,
            ) {
                background.flatMap { picture in
                    let radius =
                        Double(blurRadius) / 4 * Double(picture.pixels.width)
                        / Double(picture.image.width)
                    let key = Int(radius.rounded())
                    return picture.cachedBlur(key)
                        ?? picture.keep(picture.pixels.blurred(radius: radius), radius: key)
                }
            }
            ProvideGlassBackground(blurred ?? background?.image) { content(layerState) }
        }
    }
}
