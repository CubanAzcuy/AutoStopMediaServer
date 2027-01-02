import CoreUILogic

/// Made-up posters for the demos, in place of bundled pictures: a gradient between two random
/// colours with a few soft circles over it. The same `seed` always makes the same poster.
public enum ColorPosters {
    public static let width = 480
    public static let height = 720
    private static let circles = 5
    /// How much of a circle's colour covers what is under it.
    private static let circleAlpha = Double(0x60) / 255

    public static func make(
        seed: Int32,
        width: Int = ColorPosters.width,
        height: Int = ColorPosters.height,
    ) -> PixelImage {
        var random = KotlinRandom(seed: seed)
        let start = randomColor(&random)
        let end = randomColor(&random)
        let drawn = (0..<circles)
            .map { _ in PosterCircle(random: &random, width: width, height: height) }
        var pixels = [UInt32](repeating: 0, count: width * height)
        let diagonal = Double(width * width + height * height)
        for row in 0..<height {
            for column in 0..<width {
                // How far along the line from the top left to the bottom right corner.
                let along = Double(column * width + row * height) / diagonal
                var color = start.mixed(with: end, fraction: min(max(along, 0), 1), alpha: 1)
                for circle in drawn where circle.covers(column: column, row: row) {
                    color = color.mixed(with: circle.color, fraction: circleAlpha, alpha: 1)
                }
                pixels[row * width + column] = argb(color)
            }
        }
        return PixelImage(width: width, height: height, pixels: pixels)
    }

    /// A bright, fully opaque colour.
    fileprivate static func randomColor(_ random: inout KotlinRandom) -> RGBColor {
        let hue = Double(random.nextFloat()) * 360
        let saturation = 0.55 + Double(random.nextFloat()) * 0.4
        let value = 0.55 + Double(random.nextFloat()) * 0.4
        return color(hue: hue, saturation: saturation, value: value)
    }

    private static func color(hue: Double, saturation: Double, value: Double) -> RGBColor {
        let sector = hue / 60
        let chroma = value * saturation
        let second = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
        let base = value - chroma
        let pure =
            switch Int(sector) % 6 {
                case 0: RGBColor(red: chroma, green: second, blue: 0)
                case 1: RGBColor(red: second, green: chroma, blue: 0)
                case 2: RGBColor(red: 0, green: chroma, blue: second)
                case 3: RGBColor(red: 0, green: second, blue: chroma)
                case 4: RGBColor(red: second, green: 0, blue: chroma)
                default: RGBColor(red: chroma, green: 0, blue: second)
            }
        return RGBColor(red: pure.red + base, green: pure.green + base, blue: pure.blue + base)
    }

    private static func argb(_ color: RGBColor) -> UInt32 {
        0xFF00_0000 | UInt32((color.red * 255).rounded()) << 16 | UInt32(
            (color.green * 255).rounded()
        ) << 8
            | UInt32((color.blue * 255).rounded())
    }
}

private struct PosterCircle {
    let color: RGBColor
    let centreX: Double
    let centreY: Double
    let radius: Double

    init(random: inout KotlinRandom, width: Int, height: Int) {
        color = ColorPosters.randomColor(&random)
        centreX = Double(random.nextFloat()) * Double(width)
        centreY = Double(random.nextFloat()) * Double(height)
        radius = Double(width) * (0.15 + Double(random.nextFloat()) * 0.35)
    }

    func covers(column: Int, row: Int) -> Bool {
        let across = Double(column) - centreX
        let down = Double(row) - centreY
        return across * across + down * down <= radius * radius
    }
}
