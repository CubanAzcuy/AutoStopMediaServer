import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The long side, in pixels, of the copy glass keeps of the picture behind it: it is only blurred
/// and sampled.
private let glassCopyLongSide = 480

/// Tells the glass in `content` which picture is behind it, and sets the glass and text colours
/// from it.
///
/// Glass needs the picture itself only where it can't blur live; elsewhere only its colours are
/// used. `frame`: where the picture is drawn, when it doesn't fill the window. A nil `image` means
/// "no picture yet": the colours stay as they are. Its pixels are read here, on the main thread,
/// unless `GlassBackground.prepare` has read them: call it first for a large picture.
@Composable
public func ProvideGlassBackground(
    _ image: ImageBitmap?,
    frame: GlassFrame? = nil,
    content: @escaping () -> Void,
) {
    let background = remember(image) { image.map { GlassBackground.forImage($0) } }
    CompositionLocalProvider(
        LocalGlassBackground.provides(background),
        LocalGlassColors.provides(background?.colors.glassColors ?? LocalGlassColors.current),
        LocalGlassFrame.provides(frame),
        content: content,
    )
}

/// The picture behind the glass, set by `ProvideGlassBackground`.
public final class GlassBackground {
    /// The last few pictures, the most recently used last. Used on the main thread.
    private static let kept = 8
    private nonisolated(unsafe) static var recent: [GlassBackground] = []

    public let image: ImageBitmap
    /// A small copy of `image`'s pixels.
    public let pixels: PixelImage
    public let colors: PictureColors
    /// Blurred copies by radius: every glass element with the same blur shares one.
    private var blurredCopies: [Int: ImageBitmap] = [:]

    private init(image: ImageBitmap, copy: GlassCopy) {
        self.image = image
        pixels = copy.pixels
        colors = copy.colors
    }

    static func forImage(_ image: ImageBitmap) -> GlassBackground {
        let background =
            recent.first { $0.image === image }
            ?? GlassBackground(image: image, copy: GlassCopy(of: image))
        keep(background)
        return background
    }

    /// Reads `image` away from the main thread, so that `forImage` finds it ready.
    @MainActor
    @discardableResult
    static func prepare(_ image: ImageBitmap) async -> GlassBackground {
        if let found = recent.first(where: { $0.image === image }) { return found }
        let copy = await Task.detached { GlassCopy(of: image) }.value
        let background =
            recent.first { $0.image === image } ?? GlassBackground(image: image, copy: copy)
        keep(background)
        return background
    }

    static func keep(_ background: GlassBackground) {
        recent.removeAll { $0 === background }
        recent.append(background)
        if recent.count > kept { recent.removeFirst() }
    }

    func cachedBlur(_ radius: Int) -> ImageBitmap? { blurredCopies[radius] }

    func keep(_ blurred: PixelImage, radius: Int) -> ImageBitmap? {
        let copy = blurredCopies[radius] ?? makeImageBitmap(blurred)
        blurredCopies[radius] = copy
        return copy
    }
}

/// What glass takes from a picture: a small copy of its pixels, and its colours.
private struct GlassCopy: Sendable {
    let pixels: PixelImage
    let colors: PictureColors

    init(of image: ImageBitmap) {
        let full = image.pixelImage()
        pixels = full.shrunk(longSide: glassCopyLongSide)
        colors = full.sampleColors()
    }
}

/// The picture behind the glass, or nil: glass is then tint only where it can't blur live.
public let LocalGlassBackground = compositionLocalOf { nil as GlassBackground? }

/// Whether the picture behind the glass is dark.
@Composable
public func backgroundIsDark() -> Bool { LocalGlassColors.current.isDark }
