import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Where a glass background picture is drawn on screen, for one that doesn't fill the window, such
/// as a card's own picture. The blurred copy glass shows (Android 12 and older, Linux) needs to
/// know it. Without a frame the picture is taken to fill the window.
public final class GlassFrame {
    /// The picture's size in points; nil until laid out. Read in composition: it sets the blur's
    /// scale.
    let size = mutableStateOf(nil as CGSize?)
    /// The picture's top left in the window. Read only while drawing, so moving never recomposes.
    let topLeft = mutableStateOf(CGPoint.zero)

    public init() {}
}

@Composable
public func rememberGlassFrame() -> GlassFrame { remember { GlassFrame() } }

extension Modifier {
    /// On the picture glass blurs: keeps `frame` up to date with where it is on screen.
    public __consuming func glassFrame(_ frame: GlassFrame) -> Modifier {
        onGloballyPositioned { coordinates in
            frame.topLeft.value = coordinates.positionInWindow
            let size = CGSize(width: coordinates.size.width, height: coordinates.size.height)
            if frame.size.value != size { frame.size.value = size }
        }
    }
}

extension Modifier {
    /// `glassFrame` on a card's picture, only where the frame is used (glass that can't blur live):
    /// elsewhere no card reports where it is as it scrolls. The same for the whole run, so a
    /// modifier chain keeps its shape.
    __consuming func cardGlassFrame(_ frame: GlassFrame) -> Modifier {
        liveGlassSupported ? self : glassFrame(frame)
    }
}

/// The frame of the `LocalGlassBackground` picture; nil: the picture fills the window.
let LocalGlassFrame = staticCompositionLocalOf { nil as GlassFrame? }
