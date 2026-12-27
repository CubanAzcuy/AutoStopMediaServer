/// Linking a title's Common Sense page by hand. In Kotlin this is part of `CommonSenseSync` (integrations/commonsense), which is not ported
/// yet: `NoCommonSenseSync` stands in, so the age badge only opens a review that is already saved.
public protocol CommonSenseSync: Sendable {
    /// Whether a page linked by hand is read at all.
    var canLink: Bool { get }

    /// Links `itemId` on the server at `baseUrl` to the review at `pageUrl`, read in the background.
    func linkPage(baseUrl: String, itemId: String, pageUrl: String)
}

/// Nothing reads Common Sense yet.
public struct NoCommonSenseSync: CommonSenseSync {
    public var canLink: Bool { false }

    public init() {}

    public func linkPage(baseUrl: String, itemId: String, pageUrl: String) {}
}
