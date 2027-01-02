/// Kotlin's `Random(seed)` (its xorwow generator) and what of it the drawn scene uses, so that a
/// seed gives the same picture here as in the Kotlin app.
public struct KotlinRandom: Sendable {
    private var x: UInt32
    private var y: UInt32
    private var z: UInt32 = 0
    private var w: UInt32 = 0
    private var v: UInt32
    private var addend: UInt32

    public init(seed: Int32) {
        let low = UInt32(bitPattern: seed)
        let high = UInt32(bitPattern: seed >> 31)
        x = low
        y = high
        v = ~low
        addend = (low << 10) ^ (high >> 4)
        for _ in 0..<64 { _ = nextInt() }
    }

    public mutating func nextInt() -> UInt32 {
        var t = x
        t ^= t >> 2
        x = y
        y = z
        z = w
        let previous = v
        w = previous
        t = (t ^ (t << 1)) ^ previous ^ (previous << 4)
        v = t
        addend = addend &+ 362437
        return t &+ addend
    }

    /// The top `bitCount` bits of the next number, 1 to 32.
    private mutating func nextBits(_ bitCount: Int) -> UInt32 {
        let next = nextInt()
        return bitCount == 0 ? 0 : next >> (32 - bitCount)
    }

    /// From 0 up to, not including, `bound`.
    public mutating func nextInt(_ bound: Int) -> Int {
        precondition(bound > 0 && bound <= Int(Int32.max), "a bound above zero")
        if bound & -bound == bound { return Int(nextBits(bound.trailingZeroBitCount)) }
        while true {
            let bits = Int32(bitPattern: nextInt() >> 1)
            let value = bits % Int32(bound)
            if bits &- value &+ Int32(bound - 1) >= 0 { return Int(value) }
        }
    }

    public mutating func nextInt(_ from: Int, _ until: Int) -> Int { from + nextInt(until - from) }

    public mutating func nextFloat() -> Float { Float(nextBits(24)) / Float(1 << 24) }

    public mutating func nextBoolean() -> Bool { nextBits(1) != 0 }

    public mutating func shuffled<Element>(_ elements: [Element]) -> [Element] {
        var result = elements
        for index in stride(from: result.count - 1, to: 0, by: -1) {
            result.swapAt(index, nextInt(index + 1))
        }
        return result
    }
}
