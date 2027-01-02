import DataLibraryApi
import SdkApi

/// Only titles that fit in the time left (`clock`; an untimed account keeps everything). A title's
/// length is what the server sent, else what's saved (`saved`, the owner's library); what's left of
/// one part-way through is what counts, so this runs after the account's own resume points are in.
/// One with no known length is left out (it might not fit). Shows stay (their overview offers the
/// next episode, if it fits).
struct TimeRule: TitleRule {
    let clock: any WatchClock
    let saved: SavedCatalog

    var limits: Bool { clock.session != .unlimited }

    func keep(_ titles: [MediaItem]) async throws -> [MediaItem] {
        if !limits { return titles }
        let lengths = try await saved.runtimes()
        return titles.filter { fits($0, lengths: lengths) }
    }

    private func fits(_ title: MediaItem, lengths: [String: Int64]) -> Bool {
        if title.type == .series { return true }
        guard let length = title.runtime ?? lengths[title.id].map({ .milliseconds($0) }) else {
            return false
        }
        let left = max(length - (title.userData.resumePosition ?? .zero), .zero)
        return clock.fits(left)
    }
}
