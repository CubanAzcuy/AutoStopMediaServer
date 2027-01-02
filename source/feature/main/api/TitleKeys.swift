import SwiftMultiplatformNavigation

// Where a tab sends a title that was opened: the shell hands these to the app, which opens the
// title's page or the player over it.

/// A title's page (Kotlin's `MovieDetails`, and the simple look's overview).
public struct TitleDetails: NavKey {
    public var itemId: String
    public init(itemId: String) { self.itemId = itemId }
}

/// A title playing from `startMs` (Kotlin's `Player`), with the version and tracks picked on its
/// page (nil: the server's defaults). `fromDetails`: opened from a title's page, so the player goes
/// back there.
public struct TitlePlayer: NavKey {
    public var itemId: String
    public var startMs: Int64
    public var versionId: String?
    public var audioId: String?
    public var subtitleId: String?
    public var fromDetails: Bool
    public init(
        itemId: String,
        startMs: Int64,
        versionId: String? = nil,
        audioId: String? = nil,
        subtitleId: String? = nil,
        fromDetails: Bool = false,
    ) {
        self.itemId = itemId
        self.startMs = startMs
        self.versionId = versionId
        self.audioId = audioId
        self.subtitleId = subtitleId
        self.fromDetails = fromDetails
    }
}
