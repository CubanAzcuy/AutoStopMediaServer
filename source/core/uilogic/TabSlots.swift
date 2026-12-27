/// How much of a drag past the first or last tab the pill follows, and the most it goes.
private let pastEndGive = 0.35
private let pastEndMost = 7.0

/// The equal places of a tab bar's tabs, for the pill that slides between them. A position is counted in tabs: 0 is the first one, 1.5 is
/// half way from the second to the third. `x` runs from the left edge of the tabs.
public struct TabSlots: Equatable, Sendable {
    public var width: Double
    public var count: Int
    public var rightToLeft: Bool

    public init(width: Double, count: Int, rightToLeft: Bool = false) {
        self.width = width
        self.count = count
        self.rightToLeft = rightToLeft
    }

    public var slotWidth: Double { count > 0 ? max(width, 0) / Double(count) : 0 }

    /// The left edge of the pill at `position`. Past an end it goes on by as much as the position does.
    public func pillStart(at position: Double) -> Double {
        let fromStart = position * slotWidth
        return rightToLeft ? width - slotWidth - fromStart : fromStart
    }

    /// The finger's place, counted in tabs. Past the middle of an end tab it gives a little and no more.
    public func position(of x: Double) -> Double {
        guard count > 0, slotWidth > 0 else { return 0 }
        let fromStart = rightToLeft ? width - x : x
        let position = fromStart / slotWidth - 0.5
        let last = Double(count - 1)
        if position >= 0 && position <= last { return position }
        let end = position < 0 ? 0 : last
        let pull = (position - end) * slotWidth * pastEndGive
        return end + pastEndMost * pull / (pastEndMost + abs(pull)) / slotWidth
    }

    /// The tab a position is nearest to.
    public func tab(at position: Double) -> Int {
        max(0, min(count - 1, Int(position.rounded())))
    }

    /// Whether `x` is on the tab `index`.
    public func contains(_ x: Double, tab index: Int) -> Bool {
        x >= pillStart(at: Double(index)) && x < pillStart(at: Double(index)) + slotWidth
    }
}
