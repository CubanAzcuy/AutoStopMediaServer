import CoreBasics

// The drawn background, as what to draw. Layers, back to front:
//   1. gradient       the palette's base colours, at a random angle
//   2. glows          a few large soft radial blobs
//   3. lines          a band of thin parallel diagonals, plus a few long lines across
//   4. shapes         rings, filled circles, polygons and rounded squares, faint
//   5. constellation  dots joined to their nearest neighbours
// Everything is placed in fractions of the screen, so it fits any size. Same seed, same picture.
// CoreUI draws it.

/// The colours of a generated picture, 0xRRGGBB. `base`: the gradient underneath, exactly 3 colours
/// (so every palette draws the same layout); `shuffleBase` mixes their order per seed, off keeps
/// them in order. `shapes`: glows, lines and shapes pick from these evenly, so a colour's share is
/// its count. `stars`: the constellation dots, the first three times out of four.
public struct ScenePalette: Equatable, Hashable, Sendable {
    /// Dark purples, mostly purple shapes with blue as an accent. The app's default, and
    /// Jellyfin's.
    public static let purple = ScenePalette(
        base: [0x1A0B33, 0x250F4A, 0x140A3A],
        shapes: [0x7B3FE4, 0x8E44F0, 0x9D5CFF, 0xB66DFF, 0x6A3BD8, 0x5B4BFF, 0x4A5BFF, 0x3A7BFF],
        star: 0xC9A8FF,
        otherStar: 0xA9B8FF,
    )

    /// Grey to black, with Plex's yellows and oranges on top.
    public static let plex = ScenePalette(
        base: [0x3A3A3F, 0x1E1E21, 0x080808],
        shapes: [0xF6BE17, 0xE5A00D, 0xF0A51C, 0xF2C94C, 0xCC7A26, 0xD9822B, 0xE59A2F, 0xB8641E],
        star: 0xFFD27A,
        otherStar: 0xF6BE17,
        shuffleBase: false,
    )

    public let base: [UInt32]
    public let shapes: [UInt32]
    public let star: UInt32
    public let otherStar: UInt32
    public let shuffleBase: Bool

    public init(
        base: [UInt32],
        shapes: [UInt32],
        star: UInt32,
        otherStar: UInt32,
        shuffleBase: Bool = true,
    ) {
        precondition(base.count == 3, "base needs exactly 3 colours")
        self.base = base
        self.shapes = shapes
        self.star = star
        self.otherStar = otherStar
        self.shuffleBase = shuffleBase
    }
}

/// A place as fractions of the screen.
public struct ScenePoint: Equatable, Sendable {
    public var x: Float
    public var y: Float

    public init(_ x: Float, _ y: Float) {
        self.x = x
        self.y = y
    }

    func distanceSquared(to other: ScenePoint) -> Float {
        let across = other.x - x
        let down = other.y - y
        return across * across + down * down
    }
}

/// A colour, 0xRRGGBB, and how solid it is.
public struct SceneColor: Equatable, Sendable {
    public var rgb: UInt32
    public var alpha: Float

    public init(_ rgb: UInt32, _ alpha: Float) {
        self.rgb = rgb
        self.alpha = alpha
    }
}

/// `radius`: a fraction of the longer side.
public struct SceneGlow: Equatable, Sendable {
    public var center: ScenePoint
    public var radius: Float
    public var color: SceneColor
}

/// `width`: in dp of a 1440 dp long side.
public struct SceneLine: Equatable, Sendable {
    public var from: ScenePoint
    public var to: ScenePoint
    public var color: SceneColor
    public var width: Float
}

public enum SceneShapeKind: Equatable, Sendable { case ring, circle, polygon, roundedSquare }

/// `size`: half its width, as a fraction of the longer side. `rotation`: in degrees.
public struct SceneShape: Equatable, Sendable {
    public var kind: SceneShapeKind
    public var center: ScenePoint
    public var size: Float
    public var sides: Int
    public var rotation: Float
    public var color: SceneColor
    public var filled: Bool
}

/// Two stars that are joined, by their places in `stars`.
public struct SceneLink: Hashable, Sendable {
    public var from: Int
    public var to: Int

    public init(_ from: Int, _ to: Int) {
        self.from = from
        self.to = to
    }
}

public struct GeometricScene: Equatable, Sendable {
    /// Of the gradient, in degrees.
    public var angle: Float
    public var base: [UInt32]
    public var glows: [SceneGlow]
    public var lines: [SceneLine]
    public var shapes: [SceneShape]
    public var stars: [ScenePoint]
    public var links: [SceneLink]
    public var starColor: UInt32

    /// The scene of `seed`. The random numbers are drawn in the same order as in the Kotlin app.
    public static func generate(seed: Int32, palette: ScenePalette) -> GeometricScene {
        var random = KotlinRandom(seed: seed)

        var glows: [SceneGlow] = []
        for _ in 0..<random.nextInt(3, 5) {
            let center = point(&random)
            let radius = 0.35 + random.nextFloat() * 0.35
            let rgb = pick(&random, palette)
            glows.append(
                SceneGlow(
                    center: center,
                    radius: radius,
                    color: SceneColor(rgb, 0.28 + random.nextFloat() * 0.18),
                )
            )
        }

        let lines = bandLines(&random, palette) + longLines(&random, palette)

        var shapes: [SceneShape] = []
        for _ in 0..<random.nextInt(12, 20) {
            shapes.append(shape(&random, palette))
        }

        // Constellation: dots, each joined to its nearest one or two neighbours.
        var stars: [ScenePoint] = []
        for _ in 0..<random.nextInt(14, 22) {
            stars.append(point(&random))
        }
        let links = links(&random, stars)

        let angle = random.nextFloat() * 360
        // Shuffle even when it isn't used, so every palette uses the same random values (same
        // layout).
        let shuffled = random.shuffled(palette.base)
        let starColor = random.nextInt(4) == 0 ? palette.otherStar : palette.star
        return GeometricScene(
            angle: angle,
            base: palette.shuffleBase ? shuffled : palette.base,
            glows: glows,
            lines: lines,
            shapes: shapes,
            stars: stars,
            links: links,
            starColor: starColor,
        )
    }

    private static func pick(_ random: inout KotlinRandom, _ palette: ScenePalette) -> UInt32 {
        palette.shapes[random.nextInt(palette.shapes.count)]
    }

    private static func point(_ random: inout KotlinRandom) -> ScenePoint {
        let x = random.nextFloat()
        return ScenePoint(x, random.nextFloat())
    }

    /// A band of parallel diagonals somewhere on screen.
    private static func bandLines(_ random: inout KotlinRandom, _ palette: ScenePalette)
        -> [SceneLine]
    {
        let sign: Float = random.nextBoolean() ? 1 : -1
        let angle = sign * (25 + random.nextFloat() * 30)
        let radians = Double(angle) * .pi / 180
        let direction = ScenePoint(Float(cos(radians)), Float(sin(radians)))
        let normal = ScenePoint(-direction.y, direction.x)
        let start = point(&random)
        let rgb = pick(&random, palette)
        var lines: [SceneLine] = []
        for index in 0..<random.nextInt(8, 14) {
            let offset = Float(index) * 0.018
            let middle = ScenePoint(start.x + normal.x * offset, start.y + normal.y * offset)
            let half = 0.12 + random.nextFloat() * 0.18
            lines.append(
                SceneLine(
                    from: ScenePoint(middle.x - direction.x * half, middle.y - direction.y * half),
                    to: ScenePoint(middle.x + direction.x * half, middle.y + direction.y * half),
                    color: SceneColor(rgb, 0.18),
                    width: 1.2,
                )
            )
        }
        return lines
    }

    /// A few long lines across it.
    private static func longLines(_ random: inout KotlinRandom, _ palette: ScenePalette)
        -> [SceneLine]
    {
        var lines: [SceneLine] = []
        for _ in 0..<random.nextInt(3, 6) {
            let from = ScenePoint(-0.1, random.nextFloat())
            let to = ScenePoint(1.1, random.nextFloat())
            let rgb = pick(&random, palette)
            lines.append(
                SceneLine(
                    from: from,
                    to: to,
                    color: SceneColor(rgb, 0.12),
                    width: 1 + random.nextFloat(),
                )
            )
        }
        return lines
    }

    private static func shape(_ random: inout KotlinRandom, _ palette: ScenePalette) -> SceneShape {
        let number = random.nextInt(4)
        let kind: SceneShapeKind =
            switch number {
                case 0: .ring
                case 1: .circle
                case 2: .polygon
                default: .roundedSquare
            }
        let center = point(&random)
        let first = random.nextFloat()
        let size = 0.03 + first * random.nextFloat() * 0.16  // mostly small, a few large
        let sides = random.nextInt(3, 7)
        let rotation = random.nextFloat() * 360
        let rgb = pick(&random, palette)
        let color = SceneColor(rgb, 0.10 + random.nextFloat() * 0.22)
        let filled = kind == .circle || random.nextInt(3) == 0
        return SceneShape(
            kind: kind,
            center: center,
            size: size,
            sides: sides,
            rotation: rotation,
            color: color,
            filled: filled,
        )
    }

    private static func links(_ random: inout KotlinRandom, _ stars: [ScenePoint]) -> [SceneLink] {
        var links: [SceneLink] = []
        var seen = Set<SceneLink>()
        for (index, star) in stars.enumerated() {
            // Nearest first; of two as near, the earlier one.
            let nearest = stars.indices.filter { $0 != index }
                .map { (other: $0, distance: star.distanceSquared(to: stars[$0])) }
                .sorted { ($0.distance, $0.other) < ($1.distance, $1.other) }
            let count = random.nextBoolean() ? 1 : 2
            for near in nearest.prefix(count) where near.distance.squareRoot() < 0.22 {
                let link = SceneLink(min(index, near.other), max(index, near.other))
                if seen.insert(link).inserted { links.append(link) }
            }
        }
        return links
    }
}
