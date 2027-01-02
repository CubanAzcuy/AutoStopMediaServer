/// What a shelf is. The UI turns each key into its own (localized) title; the server only decides
/// which shelves there are and their order. Add a kind of shelf by adding a key.
public enum ShelfKey: Hashable, Sendable {
    /// Part-way through, and next episodes (Jellyfin: resume items; Plex: On Deck).
    case continueWatching
    /// Newest in the libraries (Jellyfin: latest media; Plex: recently added).
    case latest
    /// Episodes picked at random (a sub account's Home).
    case tv
    /// Movies picked at random (a sub account's Home).
    case movies
}

/// One row of items to show as cards.
public struct Shelf: Hashable, Sendable {
    public var key: ShelfKey
    public var items: [MediaItem]

    public init(key: ShelfKey, items: [MediaItem]) {
        self.key = key
        self.items = items
    }
}

/// Shelves of items to show as cards, each `ShelfKey` at most once, in display order. Shelves with
/// no items are left out.
public struct Shelves: Hashable, Sendable, RandomAccessCollection {
    private var shelves: [Shelf] = []

    /// The shelves in the order given. A key given twice keeps its first place and its last items.
    public init(_ all: [Shelf] = []) {
        for shelf in all where !shelf.items.isEmpty {
            if let index = shelves.firstIndex(where: { $0.key == shelf.key }) {
                shelves[index] = shelf
            } else {
                shelves.append(shelf)
            }
        }
    }

    public var startIndex: Int { shelves.startIndex }
    public var endIndex: Int { shelves.endIndex }
    public subscript(position: Int) -> Shelf { shelves[position] }

    public var keys: [ShelfKey] { shelves.map(\.key) }

    public subscript(key: ShelfKey) -> [MediaItem]? { shelves.first { $0.key == key }?.items }
}

/// `Shelves` from `shelves` in the order given, leaving out empty ones.
public func shelvesOf(_ shelves: (ShelfKey, [MediaItem])...) -> Shelves {
    Shelves(shelves.map { Shelf(key: $0.0, items: $0.1) })
}
