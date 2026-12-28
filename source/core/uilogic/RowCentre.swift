/// A card as a row lays it out: its index, where it starts and how wide it is.
public struct RowSlot: Equatable, Sendable {
    public let index: Int
    public let offset: Int
    public let size: Int

    public init(index: Int, offset: Int, size: Int) {
        self.index = index
        self.offset = offset
        self.size = size
    }
}

/// The index of the card whose middle is nearest the middle of what shows of a row, from `start` to `end`; nil for an empty row.
public func centredIndex(_ slots: [RowSlot], start: Int, end: Int) -> Int? {
    let middle = (start + end) / 2
    return slots.min { abs($0.offset + $0.size / 2 - middle) < abs($1.offset + $1.size / 2 - middle) }?.index
}
