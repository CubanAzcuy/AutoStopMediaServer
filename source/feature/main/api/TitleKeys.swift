import SwiftMultiplatformNavigation

// Where a tab sends a title that was opened. There is no details screen or player yet: the shell takes these and opens nothing.

/// A title's page (Kotlin's `MovieDetails`, and the simple look's overview).
public struct TitleDetails: NavKey {
    public var itemId: String
    public init(itemId: String) { self.itemId = itemId }
}

/// A title playing from `startMs` (Kotlin's `Player`), in the picked version, audio and subtitles (the ids from `MediaVersion` and its
/// tracks). Without a version the account's last picks for the title are used. `fromDetails`: opened from the title's page, so when it
/// ends, going back is going to that page; otherwise the player puts the title's page in its place.
public struct TitlePlayer: NavKey {
    public var itemId: String
    public var startMs: Int64
    public var versionId: String?
    public var audioId: String?
    public var subtitleId: String?
    public var fromDetails: Bool
    public init(itemId: String, startMs: Int64, versionId: String? = nil, audioId: String? = nil, subtitleId: String? = nil,
                fromDetails: Bool = false) {
        self.itemId = itemId
        self.startMs = startMs
        self.versionId = versionId
        self.audioId = audioId
        self.subtitleId = subtitleId
        self.fromDetails = fromDetails
    }
}
