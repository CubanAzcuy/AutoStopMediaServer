import DataLibraryApi

/// Straight to the server: no title is shown by these, so no rule applies.
extension DefaultLibraryRepository {
    func downloadSpeed() async -> Int? { await server.downloadSpeed() }
    func endConversion(playSessionId: String) async {
        await server.endConversion(playSessionId: playSessionId)
    }
}

extension DefaultLibraryRepository {
    func reportsFinished() async { await reporting.finished() }
}
