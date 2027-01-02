import CoreBasics

// The drawn scene as a list of drawing steps in pixels, for Android's painter
// (`ScenePainter.java`), which draws it away from the main thread. The same shapes, sizes and order
// as `CoreUI`'s canvas drawing.

/// Line weights are in dp of a long side of this many, so they match a 1080p TV at any picture
/// size.
public let scenePaintLongSideDp: Float = 1440

/// A ring's outline, in dp.
private let ringStroke: Float = 1.5
/// A rounded square's corners, as a part of half its width.
private let squareCorner: Float = 0.25
private let linkAlpha: Float = 0.22
private let starAlpha: Float = 0.7
/// In dp.
private let starRadius: Float = 2.2

/// A colour as Android's signed 0xAARRGGBB.
private func argb(_ rgb: UInt32, _ alpha: Float) -> Int32 {
    let solid = UInt32((min(max(alpha, 0), 1) * 255).rounded())
    return Int32(bitPattern: solid << 24 | (rgb & 0xFF_FFFF))
}

extension GeometricScene {
    /// The steps that draw this scene `width` by `height` pixels, words separated by spaces.
    public func paintScript(width: Int, height: Int) -> String {
        var script = ScenePaintScript(width: Float(width), height: Float(height))
        script.gradient(angle: angle, base: base)
        for glow in glows { script.glow(glow) }
        for line in lines {
            script.line(
                from: line.from,
                to: line.to,
                width: line.width,
                color: argb(line.color.rgb, line.color.alpha),
                round: true,
            )
        }
        for shape in shapes { script.shape(shape) }
        for link in links {
            script.line(
                from: stars[link.from],
                to: stars[link.to],
                width: 1,
                color: argb(starColor, linkAlpha),
                round: false,
            )
        }
        for star in stars {
            script.dot(star, radius: starRadius, color: argb(starColor, starAlpha))
        }
        return script.words.joined(separator: " ")
    }
}

private struct ScenePaintScript {
    let width: Float
    let height: Float
    /// Pixels to a dp.
    let dp: Float
    var words: [String] = []

    init(width: Float, height: Float) {
        self.width = width
        self.height = height
        dp = max(width, height) / scenePaintLongSideDp
    }

    mutating func add(_ name: String, _ numbers: [Float], colors: [Int32] = []) {
        words.append(name)
        words.append(contentsOf: numbers.map { "\($0)" })
        words.append(contentsOf: colors.map { "\($0)" })
    }

    mutating func gradient(angle: Float, base: [UInt32]) {
        let radians = Double(angle) * .pi / 180
        let reach = hypot(Double(width), Double(height)) / 2
        let across = Float(cos(radians) * reach)
        let down = Float(sin(radians) * reach)
        add(
            "linear",
            [width / 2 - across, height / 2 - down, width / 2 + across, height / 2 + down],
            colors: base.map { argb($0, 1) },
        )
    }

    mutating func glow(_ glow: SceneGlow) {
        add(
            "glow",
            [glow.center.x * width, glow.center.y * height, glow.radius * max(width, height)],
            colors: [argb(glow.color.rgb, glow.color.alpha), argb(0, 0)],
        )
    }

    /// A line as a box along it, `lineWidth` dp across; a round end reaches half that past its
    /// point.
    mutating func line(
        from: ScenePoint,
        to: ScenePoint,
        width lineWidth: Float,
        color: Int32,
        round: Bool,
    ) {
        let startX = from.x * width
        let startY = from.y * height
        let acrossX = to.x * width - startX
        let acrossY = to.y * height - startY
        let length = (acrossX * acrossX + acrossY * acrossY).squareRoot()
        let thick = lineWidth * dp
        let past = round ? thick / 2 : 0
        add(
            "turn",
            [startX, startY, Float(atan2(Double(acrossY), Double(acrossX)) * 180 / .pi), 0, 0],
        )
        add("rect", [-past, -thick / 2, length + past, thick / 2, past, 0], colors: [color])
        words.append("back")
    }

    mutating func dot(_ center: ScenePoint, radius: Float, color: Int32) {
        circle(center.x * width, center.y * height, radius * dp, stroke: 0, color: color)
    }

    mutating func circle(_ x: Float, _ y: Float, _ radius: Float, stroke: Float, color: Int32) {
        add(
            "rect",
            [x - radius, y - radius, x + radius, y + radius, radius, stroke],
            colors: [color],
        )
    }

    mutating func shape(_ shape: SceneShape) {
        let x = shape.center.x * width
        let y = shape.center.y * height
        let radius = shape.size * max(width, height)
        let color = argb(shape.color.rgb, shape.color.alpha)
        let stroke: Float = shape.filled ? 0 : ringStroke * dp
        add("turn", [x, y, shape.rotation, -x, -y])
        switch shape.kind {
            case .ring, .circle:
                circle(x, y, radius, stroke: stroke, color: color)
            case .polygon:
                words.append("path")
                words.append("\(stroke)")
                words.append("\(color)")
                words.append("\(shape.sides)")
                for corner in 0..<shape.sides {
                    let angle = 2 * Double.pi * Double(corner) / Double(shape.sides) - .pi / 2
                    words.append("\(x + radius * Float(cos(angle)))")
                    words.append("\(y + radius * Float(sin(angle)))")
                }
            case .roundedSquare:
                add(
                    "rect",
                    [
                        x - radius, y - radius, x + radius, y + radius, radius * squareCorner,
                        stroke,
                    ],
                    colors: [color],
                )
        }
        words.append("back")
    }
}
