import SwiftMultiplatform
import SwiftMultiplatformGlass

// Pictures as `ImageBitmap`s. The work itself is on plain pixels (`PixelImage`), the same on every
// platform.

extension Color {
    public init(_ rgb: RGBColor) {
        self.init(Float(rgb.red), Float(rgb.green), Float(rgb.blue), Float(rgb.alpha))
    }
}

extension ImageBitmap {
    /// The pixels, copied out.
    public func pixelImage() -> PixelImage {
        var pixels = [UInt32](repeating: 0, count: width * height)
        readPixels(&pixels)
        return PixelImage(width: width, height: height, pixels: pixels)
    }

    /// The image's colours. Glass and text use them: a dark picture gets light glass, a light
    /// picture dark glass.
    public func sampleColors() -> PictureColors { pixelImage().sampleColors() }

    /// This image's colours blended into a smooth 16:9 picture.
    public func colorField(width: Int = 480, height: Int = 270) -> ImageBitmap? {
        sampleColors().colorFieldImage(width: width, height: height)
    }

    /// A blurred copy; `radius` is in this image's pixels.
    public func blurred(radius: Double) -> ImageBitmap? {
        makeImageBitmap(pixelImage().blurred(radius: radius))
    }
}

extension PictureColors {
    /// These colours' grid blended into a smooth picture.
    public func colorFieldImage(width: Int = 480, height: Int = 270) -> ImageBitmap? {
        makeImageBitmap(colorField(width: width, height: height))
    }

    /// The colours glass takes from this picture.
    public var glassColors: GlassColors {
        GlassColors(isDark: isDark, average: Color(average))
    }
}
