import SdkApi

/// The owner's watching: the server keeps it, so titles come as the server sent them.
struct ServerWatching: Watching {
    let server: any LibraryApi

    func adjust(_ titles: [MediaItem]) async throws -> [MediaItem] { titles }
    func continueWatching() async throws -> [String]? { nil }
    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> {
        await server.setPlayed(itemId: itemId, played: played)
    }
    func report(_ report: PlaybackReport) async -> ApiResult<Void> {
        await server.reportPlayback(report: report)
    }
}
