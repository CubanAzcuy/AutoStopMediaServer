import CoreBasics

/// A colour as plain numbers from 0 to 1.
public struct RGBColor: Equatable, Sendable {
    public static let black = RGBColor(red: 0, green: 0, blue: 0)
    public static let white = RGBColor(red: 1, green: 1, blue: 1)

    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// 0xAARRGGBB.
    public init(argb: UInt32) {
        self.init(
            red: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255,
            alpha: Double(argb >> 24) / 255,
        )
    }

    /// Relative luminance of an sRGB colour, as Compose's `Color.luminance()`.
    public var luminance: Double {
        0.2126 * Self.linear(red) + 0.7152 * Self.linear(green) + 0.0722 * Self.linear(blue)
    }

    public func mixed(with other: RGBColor, fraction: Double, alpha: Double) -> RGBColor {
        RGBColor(
            red: red + (other.red - red) * fraction,
            green: green + (other.green - green) * fraction,
            blue: blue + (other.blue - blue) * fraction,
            alpha: alpha,
        )
    }

    private static func linear(_ channel: Double) -> Double {
        channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
}

/// A picture's colours: its 5 by 5 grid and their average. Glass and text follow them.
public struct PictureColors: Equatable, Sendable {
    public static let plain: UInt32 = 0xFF1E_1F23
    public static let gridSide = 5
    /// Under this luminance a picture counts as dark.
    private static let darkBelow = 0.4

    public let isDark: Bool
    public let average: RGBColor
    /// Row by row, 0xAARRGGBB.
    public let grid: [UInt32]

    public init(grid: [UInt32]) {
        precondition(
            grid.count == Self.gridSide * Self.gridSide,
            "a picture's grid has 25 colours",
        )
        let colors = grid.map { RGBColor(argb: $0) }
        let count = Double(colors.count)
        let average = RGBColor(
            red: colors.reduce(0) { $0 + $1.red } / count,
            green: colors.reduce(0) { $0 + $1.green } / count,
            blue: colors.reduce(0) { $0 + $1.blue } / count,
        )
        self.grid = grid
        self.average = average
        self.isDark = average.luminance < Self.darkBelow
    }

    /// Glass tint with a hint of the picture: lighter on a dark picture, darker on a light one.
    public func tint(_ alpha: Double) -> RGBColor {
        average.mixed(with: isDark ? .white : .black, fraction: 0.8, alpha: alpha)
    }

    /// Darker, for glass that holds text.
    public func shade(_ alpha: Double) -> RGBColor {
        average.mixed(with: .black, fraction: 0.5, alpha: alpha)
    }
}
