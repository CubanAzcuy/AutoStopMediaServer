import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Tells the glass in `content` which picture is behind it, and sets the glass and text colours from it.
///
/// Glass needs the picture itself only where it can't blur live; elsewhere only its colours are used. `frame`: where the picture is
/// drawn, when it doesn't fill the window. A nil `image` means "no picture yet": the colours stay as they are.
/// Give it small pictures (a colour field, a poster thumbnail): its pixels are read on the main thread.
@Composable
public func ProvideGlassBackground(_ image: ImageBitmap?, frame: GlassFrame? = nil, content: @escaping () -> Void) {
    let background = remember(image) { image.map { GlassBackground.forImage($0) } }
    CompositionLocalProvider(LocalGlassBackground.provides(background),
                             LocalGlassColors.provides(background?.colors.glassColors ?? LocalGlassColors.current),
                             LocalGlassFrame.provides(frame),
                             content: content)
}

/// The picture behind the glass, set by `ProvideGlassBackground`.
public final class GlassBackground {
    /// The last few pictures, the most recently used last. Used while composing, on the main thread.
    private static let kept = 4
    private nonisolated(unsafe) static var recent: [GlassBackground] = []

    public let image: ImageBitmap
    public let pixels: PixelImage
    public let colors: PictureColors
    /// Blurred copies by radius: every glass element with the same blur shares one.
    private var blurredCopies: [Int: ImageBitmap] = [:]

    private init(image: ImageBitmap) {
        self.image = image
        pixels = image.pixelImage()
        colors = pixels.sampleColors()
    }

    static func forImage(_ image: ImageBitmap) -> GlassBackground {
        let background = recent.first { $0.image === image } ?? GlassBackground(image: image)
        recent.removeAll { $0 === background }
        recent.append(background)
        if recent.count > kept { recent.removeFirst() }
        return background
    }

    func cachedBlur(_ radius: Int) -> ImageBitmap? { blurredCopies[radius] }

    func keep(_ blurred: PixelImage, radius: Int) -> ImageBitmap? {
        let copy = blurredCopies[radius] ?? makeImageBitmap(blurred)
        blurredCopies[radius] = copy
        return copy
    }
}

/// The picture behind the glass, or nil: glass is then tint only where it can't blur live.
public let LocalGlassBackground = compositionLocalOf { nil as GlassBackground? }

/// Whether the picture behind the glass is dark.
@Composable
public func backgroundIsDark() -> Bool { LocalGlassColors.current.isDark }
