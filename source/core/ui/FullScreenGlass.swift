import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A glass layer over the whole screen, blurring the background, with `content` on top. Glass in `content` sits on this layer: pass the
/// `HazeState` it receives to that glass.
@Composable
public func FullScreenGlass(_ hazeState: HazeState, blurRadius: CGFloat, tint: Color, modifier: Modifier = .empty,
                            content: @escaping (HazeState) -> Void) {
    let layerState = rememberHazeState()
    let background = LocalGlassBackground.current
    Box(modifier.fillMaxSize()) {
        Box(Modifier.empty.fillMaxSize().glassSource(layerState)
            .hourGlass(hazeState, shape: .rectangle, tint: tint, blurRadius: blurRadius))
        if liveGlassSupported {
            content(layerState)
        } else {
            // Without live blur, the picture glass in `content` sees is the blurred one. It is small, so blurring here is quick.
            let blurred = remember(background.map { ObjectIdentifier($0).hashValue } ?? 0, blurRadius) {
                background?.image.blurred(radius: Double(blurRadius) / 4)
            }
            ProvideGlassBackground(blurred ?? background?.image) { content(layerState) }
        }
    }
}
