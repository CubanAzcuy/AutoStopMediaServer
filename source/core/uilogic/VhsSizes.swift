// A wall of VHS tapes, spine out: its sizes, and the sums behind a spine's colours and its rental
// case.

/// A spine's width on a TV and on a phone; a spine is about 5.6× as tall. The other sizes of a
/// spine and of the wall go with its width.
public let vhsCouchSpineWidth = 40.0
/// How much larger the tapes are in a computer or tablet window, which is looked at from closer.
public let vhsDeskScale = 1.5
public let vhsSpineAspect = 5.6
public let vhsSpineGap = 6.0
public let vhsShelfGap = 24.0
/// Space before the letter rail on the right (see `VhsWall`).
public let vhsRailGap = 16.0
/// Space after the letter rail, to the screen's right edge.
public let vhsRailEndGap = 24.0
/// The rail: its spots' size, and all 27 of them.
public let railSpotWidth = 24.0
public let railSpotHeight = 16.0
public let railHeight = Double(railLetters.count) * railSpotHeight

/// How wide the wall's spines are: larger in a window on a computer or tablet (not a TV, its
/// shorter side at least as wide as a medium window).
public func vhsSpineWidth(device: DeviceKind, windowWidth: Double, windowHeight: Double) -> Double {
    let roomy = device != .tv && min(windowWidth, windowHeight) >= WindowClass.mediumLowerBound
    return roomy ? vhsCouchSpineWidth * vhsDeskScale : vhsCouchSpineWidth
}

/// The rail is left out of a window too low to hold all its letters.
public func vhsRailFits(windowHeight: Double, top: Double, bottomInset: Double) -> Bool {
    windowHeight - top - bottomInset >= railHeight
}

/// The paper of a rental case's spine (0xRRGGBB).
public let rentalPaper = 0xF3F2EE

/// A spine of `color` (0xRRGGBB; nil: a rental case) takes black ink when it is light, else white.
public func spineTakesBlackInk(color: Int?) -> Bool {
    RGBColor(argb: 0xFF00_0000 | UInt32(truncatingIfNeeded: color ?? rentalPaper)).luminance > 0.5
}

/// One bar of a barcode, from the top.
public struct BarcodeBar: Equatable, Sendable {
    public var top: Double
    public var height: Double

    public init(top: Double, height: Double) {
        self.top = top
        self.height = height
    }
}

/// The bars of a barcode `height` tall, of varying thickness, the same for the same `seed` (the
/// title) every time, and the same as the Kotlin app's: Java's `Random` on the string's Java hash.
public func barcodeBars(seed: String, height: Double) -> [BarcodeBar] {
    var random = JavaRandom(seed: Int64(javaHash(seed)))
    let unit = height / 60
    var bars: [BarcodeBar] = []
    var barY = 0.0
    while unit > 0 && barY < height {
        let bar = unit * Double(1 + random.nextInt(3))
        if random.nextBoolean() { bars.append(BarcodeBar(top: barY, height: bar)) }
        barY += bar + unit
    }
    return bars
}

/// Java's `String.hashCode`.
func javaHash(_ text: String) -> Int32 {
    text.utf16.reduce(Int32(0)) { hash, unit in hash &* 31 &+ Int32(unit) }
}

/// Java's `java.util.Random`, as far as the barcode needs it.
struct JavaRandom {
    private static let multiplier: Int64 = 0x5_DEEC_E66D
    private static let mask: Int64 = (1 << 48) - 1
    private var state: Int64

    init(seed: Int64) { state = (seed ^ Self.multiplier) & Self.mask }

    private mutating func next(_ bits: Int) -> Int32 {
        state = (state &* Self.multiplier &+ 0xB) & Self.mask
        return Int32(truncatingIfNeeded: state >> (48 - bits))
    }

    /// Below `bound`, which is not a power of two here.
    mutating func nextInt(_ bound: Int32) -> Int32 {
        var bits: Int32
        var value: Int32
        repeat {
            bits = next(31)
            value = bits % bound
        } while bits &- value &+ (bound - 1) < 0
        return value
    }

    mutating func nextBoolean() -> Bool { next(1) != 0 }
}
