/// A picture as plain numbers: 0xAARRGGBB, row by row. The blur and the colour sampling work on
/// this, on every platform.
public struct PixelImage: Equatable, Sendable {
    /// The most `blurred` spreads a pixel, in image pixels: already a plain colour wash.
    private static let maxBlurRadius = 512.0

    public let width: Int
    public let height: Int
    public private(set) var pixels: [UInt32]

    public init(width: Int, height: Int, pixels: [UInt32]) {
        precondition(
            width > 0 && height > 0 && pixels.count == width * height,
            "a pixel for every place",
        )
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    /// Made smaller, each pixel the average of its patch.
    public func scaled(width newWidth: Int, height newHeight: Int) -> PixelImage {
        var result = [UInt32](repeating: 0, count: newWidth * newHeight)
        for row in 0..<newHeight {
            let top = row * height / newHeight
            let bottom = max(top + 1, (row + 1) * height / newHeight)
            for column in 0..<newWidth {
                let left = column * width / newWidth
                let right = max(left + 1, (column + 1) * width / newWidth)
                var sum = ChannelSum()
                for y in top..<bottom {
                    for x in left..<right { sum.add(pixels[y * width + x]) }
                }
                result[row * newWidth + column] = sum.average((bottom - top) * (right - left))
            }
        }
        return PixelImage(width: newWidth, height: newHeight, pixels: result)
    }

    /// Made smaller, keeping its shape, until neither side is longer than `longSide`; itself when
    /// it already is.
    public func shrunk(longSide: Int) -> PixelImage {
        let long = max(width, height)
        if long <= longSide { return self }
        return scaled(
            width: max(1, width * longSide / long),
            height: max(1, height * longSide / long),
        )
    }

    /// The colours: shrunk to 5 by 5, then averaged.
    public func sampleColors() -> PictureColors {
        PictureColors(
            grid: scaled(width: PictureColors.gridSide, height: PictureColors.gridSide).pixels
        )
    }

    /// A blurred copy. `radius` is in this image's pixels. The image is first shrunk until the blur
    /// is about 3 pixels wide, then box blurred, so the result is smaller and is drawn stretched
    /// with smooth filtering.
    public func blurred(radius: Double) -> PixelImage {
        // Written this way round so NaN returns too.
        if !(radius >= 0.5) { return self }
        let limited = min(radius, Self.maxBlurRadius)
        let scale = min(max(3 / limited, 1.0 / 32), 1)
        let small = scaled(
            width: max(1, Int((Double(width) * scale).rounded())),
            height: max(1, Int((Double(height) * scale).rounded())),
        )
        return small.boxBlurred(radius: max(1, Int((limited * scale).rounded())), passes: 2)
    }

    /// Each pixel becomes the average of the pixels within `radius` of it, across then down.
    private func boxBlurred(radius: Int, passes: Int) -> PixelImage {
        var result = pixels
        var scratch = pixels
        for _ in 0..<passes {
            blurLines(result, into: &scratch, radius: radius, horizontal: true)
            blurLines(scratch, into: &result, radius: radius, horizontal: false)
        }
        return PixelImage(width: width, height: height, pixels: result)
    }

    /// One direction of the box blur, as a running sum: add the pixel entering the window, drop the
    /// one leaving.
    private func blurLines(
        _ source: [UInt32],
        into target: inout [UInt32],
        radius: Int,
        horizontal: Bool,
    ) {
        let lines = horizontal ? height : width
        let length = horizontal ? width : height
        let step = horizontal ? 1 : width
        let windowSize = 2 * radius + 1
        for line in 0..<lines {
            let start = horizontal ? line * width : line
            var sum = ChannelSum()
            for position in -radius...radius {
                sum.add(source[start + min(max(position, 0), length - 1) * step])
            }
            for position in 0..<length {
                target[start + position * step] = sum.average(windowSize)
                sum.add(source[start + min(position + radius + 1, length - 1) * step])
                sum.remove(source[start + max(position - radius, 0) * step])
            }
        }
    }
}

private struct ChannelSum {
    var alpha = 0
    var red = 0
    var green = 0
    var blue = 0

    mutating func add(_ pixel: UInt32) {
        alpha += Int(pixel >> 24)
        red += Int((pixel >> 16) & 0xFF)
        green += Int((pixel >> 8) & 0xFF)
        blue += Int(pixel & 0xFF)
    }

    mutating func remove(_ pixel: UInt32) {
        alpha -= Int(pixel >> 24)
        red -= Int((pixel >> 16) & 0xFF)
        green -= Int((pixel >> 8) & 0xFF)
        blue -= Int(pixel & 0xFF)
    }

    func average(_ count: Int) -> UInt32 {
        UInt32(alpha / count) << 24 | UInt32(red / count) << 16 | UInt32(green / count) << 8
            | UInt32(blue / count)
    }
}

extension PictureColors {
    /// The 5 by 5 grid blended into a smooth picture: the colours without the picture. Each pixel
    /// mixes the four nearest grid colours with an eased weight; plain scaling leaves visible seams
    /// when 5 by 5 is stretched this far.
    public func colorField(width: Int = 480, height: Int = 270) -> PixelImage {
        var pixels = [UInt32](repeating: 0, count: width * height)
        for pixelY in 0..<height {
            let gridY = Double(pixelY) * 4 / Double(max(height - 1, 1))
            let row = min(Int(gridY), 3)
            let down = eased(gridY - Double(row))
            for pixelX in 0..<width {
                let gridX = Double(pixelX) * 4 / Double(max(width - 1, 1))
                let column = min(Int(gridX), 3)
                let across = eased(gridX - Double(column))
                let corners = GridCell(
                    topLeft: grid[row * 5 + column],
                    topRight: grid[row * 5 + column + 1],
                    bottomLeft: grid[(row + 1) * 5 + column],
                    bottomRight: grid[(row + 1) * 5 + column + 1],
                )
                pixels[pixelY * width + pixelX] =
                    0xFF00_0000 | corners.mix(16, across: across, down: down) << 16
                    | corners.mix(8, across: across, down: down) << 8
                    | corners.mix(0, across: across, down: down)
            }
        }
        return PixelImage(width: width, height: height, pixels: pixels)
    }

    private func eased(_ fraction: Double) -> Double { fraction * fraction * (3 - 2 * fraction) }
}

private struct GridCell {
    let topLeft: UInt32
    let topRight: UInt32
    let bottomLeft: UInt32
    let bottomRight: UInt32

    func mix(_ shift: UInt32, across: Double, down: Double) -> UInt32 {
        let first = Double((topLeft >> shift) & 0xFF)
        let second = Double((bottomLeft >> shift) & 0xFF)
        let top = first + (Double((topRight >> shift) & 0xFF) - first) * across
        let bottom = second + (Double((bottomRight >> shift) & 0xFF) - second) * across
        return UInt32(top + (bottom - top) * down)
    }
}
