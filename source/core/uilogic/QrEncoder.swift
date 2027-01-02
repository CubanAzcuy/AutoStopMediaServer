/// A QR code's squares: byte mode, error correction M (about 15% of damage is recovered), versions
/// 1 to 10, so up to 213 bytes of UTF-8. That holds any sign-in address. The Kotlin app used ZXing
/// for this.
public struct QrMatrix: Equatable, Sendable {
    public let size: Int
    /// Row by row; true is a dark square.
    public private(set) var modules: [Bool]
    /// The squares that belong to the code's own patterns, which neither data nor the mask may
    /// touch.
    private var fixed: [Bool]

    public subscript(column: Int, row: Int) -> Bool { modules[row * size + column] }

    private static let dataCodewords = [16, 28, 44, 64, 86, 108, 124, 154, 182, 216]
    private static let correctionPerBlock = [10, 16, 26, 18, 24, 16, 18, 22, 22, 26]
    private static let blockCounts = [1, 1, 1, 2, 2, 4, 4, 4, 5, 5]
    private static let alignmentPlaces = [
        [], [6, 18], [6, 22], [6, 26], [6, 30], [6, 34], [6, 22, 38], [6, 24, 42], [6, 26, 46],
        [6, 28, 50],
    ]

    /// Nil when `text` is too long.
    public init?(_ text: String) {
        let bytes = Array(text.utf8)
        // The count takes 8 bits up to version 9 and 16 from version 10; the mode takes 4.
        guard
            let index = Self.dataCodewords.indices.first(where: { index in
                4 + (index < 9 ? 8 : 16) + bytes.count * 8 <= Self.dataCodewords[index] * 8
            })
        else { return nil }
        let version = index + 1
        size = 17 + 4 * version
        modules = [Bool](repeating: false, count: size * size)
        fixed = modules
        drawPatterns(version: version)
        let codewords = Self.interleaved(Self.data(bytes, version: version), version: version)
        place(codewords)
        chooseMask()
    }

    /// The data codewords: mode, count, bytes, end mark and padding.
    private static func data(_ bytes: [UInt8], version: Int) -> [UInt8] {
        let capacity = dataCodewords[version - 1] * 8
        var bits = BitBuffer()
        bits.append(0b0100, count: 4)
        bits.append(bytes.count, count: version < 10 ? 8 : 16)
        for byte in bytes { bits.append(Int(byte), count: 8) }
        bits.append(0, count: min(4, capacity - bits.values.count))
        bits.append(0, count: (8 - bits.values.count % 8) % 8)
        var codewords = bits.bytes
        var pad: UInt8 = 0xEC
        while codewords.count < dataCodewords[version - 1] {
            codewords.append(pad)
            pad = pad == 0xEC ? 0x11 : 0xEC
        }
        return codewords
    }

    /// Splits into blocks, adds each block's Reed-Solomon bytes and weaves the blocks together.
    private static func interleaved(_ data: [UInt8], version: Int) -> [UInt8] {
        let blockCount = blockCounts[version - 1]
        let shortLength = data.count / blockCount
        let longBlocks = data.count % blockCount
        let divisor = ReedSolomon.divisor(degree: correctionPerBlock[version - 1])
        var blocks: [[UInt8]] = []
        var start = 0
        for block in 0..<blockCount {
            let length = shortLength + (block < blockCount - longBlocks ? 0 : 1)
            blocks.append(Array(data[start..<start + length]))
            start += length
        }
        let corrections = blocks.map { ReedSolomon.remainder($0, divisor: divisor) }
        var result: [UInt8] = []
        for position in 0...shortLength {
            for block in blocks where position < block.count { result.append(block[position]) }
        }
        for position in 0..<divisor.count {
            for correction in corrections { result.append(correction[position]) }
        }
        return result
    }

    private mutating func set(_ column: Int, _ row: Int, _ dark: Bool) {
        modules[row * size + column] = dark
        fixed[row * size + column] = true
    }

    private mutating func drawPatterns(version: Int) {
        for position in 0..<size {
            set(6, position, position % 2 == 0)
            set(position, 6, position % 2 == 0)
        }
        drawFinder(column: 3, row: 3)
        drawFinder(column: size - 4, row: 3)
        drawFinder(column: 3, row: size - 4)
        let places = Self.alignmentPlaces[version - 1]
        for row in places.indices {
            for column in places.indices {
                let onFinder =
                    row == 0 && column == 0 || row == 0 && column == places.count - 1
                    || row == places.count - 1 && column == 0
                if !onFinder { drawAlignment(column: places[column], row: places[row]) }
            }
        }
        drawFormat(mask: 0)  // holds its place until the mask is chosen
        if version >= 7 { drawVersion(version) }
    }

    /// The big square in three corners, with the light ring around it.
    private mutating func drawFinder(column: Int, row: Int) {
        for down in -4...4 {
            for across in -4...4 {
                let ring = max(abs(across), abs(down))
                let x = column + across
                let y = row + down
                if x >= 0 && x < size && y >= 0 && y < size { set(x, y, ring != 2 && ring != 4) }
            }
        }
    }

    private mutating func drawAlignment(column: Int, row: Int) {
        for down in -2...2 {
            for across in -2...2 {
                set(column + across, row + down, max(abs(across), abs(down)) != 1)
            }
        }
    }

    /// Which error correction and mask, twice, with its own correction bits.
    private mutating func drawFormat(mask: Int) {
        var remainder = mask  // level M is 00
        for _ in 0..<10 { remainder = (remainder << 1) ^ ((remainder >> 9) * 0x537) }
        let bits = (mask << 10 | remainder) ^ 0x5412
        for position in 0...5 { set(8, position, bits >> position & 1 != 0) }
        set(8, 7, bits >> 6 & 1 != 0)
        set(8, 8, bits >> 7 & 1 != 0)
        set(7, 8, bits >> 8 & 1 != 0)
        for position in 9..<15 { set(14 - position, 8, bits >> position & 1 != 0) }
        for position in 0..<8 { set(size - 1 - position, 8, bits >> position & 1 != 0) }
        for position in 8..<15 { set(8, size - 15 + position, bits >> position & 1 != 0) }
        set(8, size - 8, true)
    }

    private mutating func drawVersion(_ version: Int) {
        var remainder = version
        for _ in 0..<12 { remainder = (remainder << 1) ^ ((remainder >> 11) * 0x1F25) }
        let bits = version << 12 | remainder
        for position in 0..<18 {
            let dark = bits >> position & 1 != 0
            let far = size - 11 + position % 3
            let near = position / 3
            set(far, near, dark)
            set(near, far, dark)
        }
    }

    /// Fills the free squares in two-wide columns, from the bottom right, going up and down in
    /// turn.
    private mutating func place(_ codewords: [UInt8]) {
        var bit = 0
        var right = size - 1
        while right >= 1 {
            if right == 6 { right = 5 }  // the timing column
            for step in 0..<size {
                let upward = (right + 1) & 2 == 0
                let row = upward ? size - 1 - step : step
                for column in [right, right - 1]
                where !fixed[row * size + column] && bit < codewords.count * 8 {
                    modules[row * size + column] = codewords[bit >> 3] >> (7 - bit & 7) & 1 != 0
                    bit += 1
                }
            }
            right -= 2
        }
    }

    private mutating func chooseMask() {
        var best = 0
        var bestPenalty = Int.max
        for mask in 0..<8 {
            var candidate = self
            candidate.apply(mask: mask)
            let penalty = candidate.penalty()
            if penalty < bestPenalty {
                best = mask
                bestPenalty = penalty
            }
        }
        apply(mask: best)
    }

    private mutating func apply(mask: Int) {
        for row in 0..<size {
            for column in 0..<size where !fixed[row * size + column] {
                let invert = Self.inverts(mask: mask, column: column, row: row)
                if invert { modules[row * size + column].toggle() }
            }
        }
        drawFormat(mask: mask)
    }

    /// Whether `mask` turns the module there over.
    private static func inverts(mask: Int, column: Int, row: Int) -> Bool {
        switch mask {
            case 0: (column + row) % 2 == 0
            case 1: row % 2 == 0
            case 2: column % 3 == 0
            case 3: (column + row) % 3 == 0
            case 4: (column / 3 + row / 2) % 2 == 0
            case 5: column * row % 2 + column * row % 3 == 0
            case 6: (column * row % 2 + column * row % 3) % 2 == 0
            default: ((column + row) % 2 + column * row % 3) % 2 == 0
        }
    }

    /// How hard the code is to read: long runs, blocks, shapes like a finder, and too much of one
    /// colour.
    private func penalty() -> Int {
        var total = 0
        for horizontal in [true, false] {
            for line in 0..<size {
                var run = 0
                var last = false
                var window = 0
                for position in 0..<size {
                    let dark = horizontal ? self[position, line] : self[line, position]
                    if position > 0 && dark == last { run += 1 } else { run = 1 }
                    last = dark
                    if run == 5 { total += 3 } else if run > 5 { total += 1 }
                    window = (window << 1 | (dark ? 1 : 0)) & 0x7FF
                    if position >= 10 && (window == 0b101_11010000 || window == 0b000_01011101) {
                        total += 40
                    }
                }
            }
        }
        for row in 0..<size - 1 {
            for column in 0..<size - 1 {
                let color = self[column, row]
                if self[column + 1, row] == color && self[column, row + 1] == color
                    && self[column + 1, row + 1] == color
                {
                    total += 3
                }
            }
        }
        let dark = modules.filter { $0 }.count
        return total + abs(dark * 20 - size * size * 10) / (size * size) * 10
    }
}

private struct BitBuffer {
    var values: [Bool] = []

    mutating func append(_ value: Int, count: Int) {
        for position in stride(from: count - 1, through: 0, by: -1) {
            values.append(value >> position & 1 != 0)
        }
    }

    var bytes: [UInt8] {
        stride(from: 0, to: values.count, by: 8)
            .map { start in
                values[start..<start + 8].reduce(UInt8(0)) { $0 << 1 | ($1 ? 1 : 0) }
            }
    }
}

/// Reed-Solomon over the QR code's field, GF(256) with the polynomial 0x11D.
private enum ReedSolomon {
    static func multiply(_ a: UInt8, _ b: UInt8) -> UInt8 {
        var product = 0
        for position in stride(from: 7, through: 0, by: -1) {
            product = (product << 1) ^ ((product >> 7) * 0x11D)
            product ^= Int(b >> position & 1) * Int(a)
        }
        return UInt8(product)
    }

    static func divisor(degree: Int) -> [UInt8] {
        var result = [UInt8](repeating: 0, count: degree - 1) + [1]
        var root: UInt8 = 1
        for _ in 0..<degree {
            for position in 0..<degree {
                result[position] = multiply(result[position], root)
                if position + 1 < degree { result[position] ^= result[position + 1] }
            }
            root = multiply(root, 2)
        }
        return result
    }

    static func remainder(_ data: [UInt8], divisor: [UInt8]) -> [UInt8] {
        var result = [UInt8](repeating: 0, count: divisor.count)
        for byte in data {
            let factor = byte ^ result.removeFirst()
            result.append(0)
            for position in divisor.indices {
                result[position] ^= multiply(divisor[position], factor)
            }
        }
        return result
    }
}
