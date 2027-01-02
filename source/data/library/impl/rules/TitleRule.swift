import SdkApi

/// One rule for which titles an account may see. Every account has every rule; a rule with nothing
/// to limit (no age limit, no time limit) keeps everything.
protocol TitleRule: Sendable {
    /// Whether this rule drops anything for this account right now (random picks ask for extra when
    /// one does).
    var limits: Bool { get }

    /// The titles of `titles` this account may see, in order. Throws when it can't be told.
    func keep(_ titles: [MediaItem]) async throws -> [MediaItem]
}
