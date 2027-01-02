import SdkApi

/// Whose watching an account sees: resume points, watched marks, Continue watching. The owner's are
/// the server's (`ServerWatching`); a sub account signs in as its parent, so its own are kept on
/// this device (`LocalWatching`).
protocol Watching: Sendable {
    /// `titles` with this account's watched marks and resume points.
    func adjust(_ titles: [MediaItem]) async throws -> [MediaItem]

    /// This account's own Continue watching (ids, most recent first); nil: the server's shelf is
    /// this account's.
    func continueWatching() async throws -> [String]?

    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void>

    func report(_ report: PlaybackReport) async -> ApiResult<Void>
}
