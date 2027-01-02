/// How much of a drag past the first or last tab the pill follows, and the most it goes.
private let pastEndGive = 0.35
private let pastEndMost = 7.0

/// One tab's place in a bar: its left edge and width.
public struct TabSlot: Equatable, Sendable {
    public var start: Double
    public var width: Double

    public init(start: Double, width: Double) {
        self.start = start
        self.width = width
    }

    public var centre: Double { start + width / 2 }
}

/// The places of a tab bar's tabs, in the tabs' order, for the pill that slides between them. They
/// may differ in width. A position is counted in tabs: 0 is the first one, 1.5 is half way from the
/// second to the third. `x` runs from the left edge of the bar, so right to left the first tab is
/// the one furthest right.
public struct TabSlots: Equatable, Sendable {
    public var slots: [TabSlot]
    public var rightToLeft: Bool

    public init(_ slots: [TabSlot], rightToLeft: Bool = false) {
        self.slots = slots
        self.rightToLeft = rightToLeft
    }

    /// `count` equal places that share `width`.
    public init(width: Double, count: Int, rightToLeft: Bool = false) {
        let each = count > 0 ? max(width, 0) / Double(count) : 0
        self.init(
            (0..<max(count, 0))
                .map { index in
                    let fromStart = Double(index) * each
                    return TabSlot(
                        start: rightToLeft ? width - each - fromStart : fromStart,
                        width: each,
                    )
                },
            rightToLeft: rightToLeft,
        )
    }

    /// Which way along `x` the tabs go.
    private var direction: Double { rightToLeft ? -1 : 1 }

    /// The pill's width at `position`: between two tabs, between their widths.
    public func width(at position: Double) -> Double {
        guard !slots.isEmpty else { return 0 }
        let held = max(0, min(Double(slots.count - 1), position))
        let lower = Int(held)
        let upper = min(lower + 1, slots.count - 1)
        return slots[lower].width + (slots[upper].width - slots[lower].width)
            * (held - Double(lower))
    }

    /// The pill's middle at `position`. Past an end it goes on by as much as the position does, in
    /// widths of the end tab.
    private func centre(at position: Double) -> Double {
        guard let first = slots.first, let final = slots.last else { return 0 }
        let last = Double(slots.count - 1)
        if position < 0 { return first.centre + direction * position * first.width }
        if position >= last { return final.centre + direction * (position - last) * final.width }
        let lower = Int(position)
        return slots[lower].centre + (slots[lower + 1].centre - slots[lower].centre)
            * (position - Double(lower))
    }

    /// The left edge of the pill at `position`.
    public func pillStart(at position: Double) -> Double {
        centre(at: position) - width(at: position) / 2
    }

    /// The finger's place, counted in tabs. Past the middle of an end tab it gives a little and no
    /// more.
    public func position(of x: Double) -> Double {
        guard let first = slots.first, let final = slots.last else { return 0 }
        let along = direction * x
        if along < direction * first.centre {
            return given(along - direction * first.centre, past: 0, width: first.width)
        }
        if along > direction * final.centre {
            return given(
                along - direction * final.centre,
                past: slots.count - 1,
                width: final.width,
            )
        }
        for index in slots.indices.dropLast() {
            let from = direction * slots[index].centre
            let to = direction * slots[index + 1].centre
            if along <= to && to > from { return Double(index) + (along - from) / (to - from) }
        }
        return Double(slots.count - 1)
    }

    /// The position for a finger `beyond` the middle of the end tab `end`.
    private func given(_ beyond: Double, past end: Int, width: Double) -> Double {
        guard width > 0 else { return Double(end) }
        let pull = beyond * pastEndGive
        return Double(end) + pastEndMost * pull / (pastEndMost + abs(pull)) / width
    }

    /// The tab a position is nearest to.
    public func tab(at position: Double) -> Int {
        max(0, min(slots.count - 1, Int(position.rounded())))
    }

    /// Whether `x` is on the tab `index`.
    public func contains(_ x: Double, tab index: Int) -> Bool {
        guard slots.indices.contains(index) else { return false }
        return x >= slots[index].start && x < slots[index].start + slots[index].width
    }
}
