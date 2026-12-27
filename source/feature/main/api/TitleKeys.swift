import SwiftMultiplatformNavigation

// Where a tab sends a title that was opened. There is no details screen or player yet: the shell takes these and opens nothing.

/// A title's page (Kotlin's `MovieDetails`, and the simple look's overview).
public struct TitleDetails: NavKey {
    public var itemId: String
    public init(itemId: String) { self.itemId = itemId }
}

/// A title playing from `startMs` (Kotlin's `Player`).
public struct TitlePlayer: NavKey {
    public var itemId: String
    public var startMs: Int64
    public init(itemId: String, startMs: Int64) {
        self.itemId = itemId
        self.startMs = startMs
    }
}
