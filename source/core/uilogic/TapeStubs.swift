// When a wall of tapes shows stubs, plain spines, in place of the whole tape, and when it fills
// them in. Plain decisions; the look is `VhsStub`, and which platforms use it is theirs to say.

/// How fast a wall is moving, in rows a second, over the last moment.
public struct ScrollSpeed {
    /// How far back is looked, in seconds: longer than between two steps of a mouse wheel.
    static let span = 0.12
    private var seen: [(time: Double, rows: Double)] = []

    public init() {}

    /// Where the wall is, in rows from its start, at `time` in seconds.
    public mutating func add(rows: Double, at time: Double) {
        seen.append((time, rows))
        while seen.count > 2 && time - seen[1].time >= Self.span { seen.removeFirst() }
    }

    /// Nil until there are two looks to compare.
    public var rowsPerSecond: Double? {
        guard let first = seen.first, let last = seen.last, last.time > first.time else {
            return nil
        }
        return abs(last.rows - first.rows) / (last.time - first.time)
    }
}

public enum TapeStubRules {
    /// Faster than this, tapes that come into view stay stubs: too fast to read them.
    public static let fastRowsPerSecond = 2.0
    /// How many are filled in one frame, so that none is long.
    public static let fillsPerFrame = 4

    /// Of the stubs that wait (by their index in the wall), those to fill in this frame: from the
    /// middle of the window out, and no further from it than `reach`. None while the wall moves
    /// fast, or before its speed is known. Of the filled tapes, those so far from the window that
    /// they go back to stubs: what a stub doesn't have, its pictures and badges, is let go with it.
    public static func emptyNow(filled: [Int], middle: Int, reach: Int) -> [Int] {
        guard reach > 0 else { return [] }
        return Array(filled.filter { abs($0 - middle) > reach * 2 }.sorted().prefix(fillsPerFrame))
    }

    public static func fillNow(waiting: [Int], middle: Int, reach: Int, rowsPerSecond: Double?)
        -> [Int]
    {
        guard let rowsPerSecond, rowsPerSecond <= fastRowsPerSecond else { return [] }
        return Array(
            waiting.filter { abs($0 - middle) <= reach }
                .sorted { (abs($0 - middle), $0) < (abs($1 - middle), $1) }.prefix(fillsPerFrame)
        )
    }
}
