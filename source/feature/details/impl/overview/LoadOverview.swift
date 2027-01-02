import DataLibraryApi
import SdkApi

/// A title, and for a show the episode to watch next (nil for a movie or an episode).
struct OverviewTitle: Equatable, Sendable {
    var item: MediaItem
    var nextEpisode: MediaItem?

    /// What Play plays.
    var toPlay: MediaItem { nextEpisode ?? item }
}

/// Loads a title, and works out which of a show's episodes is next.
struct LoadOverview: Sendable {
    let library: any LibraryRepository

    func callAsFunction(_ itemId: String) async -> ApiResult<OverviewTitle> {
        switch await library.details(itemId: itemId) {
            case .error(let error): return .error(error)
            case .content(let item):
                let next = item.type == .series ? await nextEpisodeOf(item.id) : nil
                return .content(OverviewTitle(item: item, nextEpisode: next))
        }
    }

    /// The one part-way through, else the first not watched after the last one watched, else the
    /// first not watched at all, else the first. Specials come last.
    private func nextEpisodeOf(_ seriesId: String) async -> MediaItem? {
        let listed = await library.episodes(seriesId: seriesId).contentOrNil ?? []
        let episodes =
            listed.filter { $0.seasonNumber != 0 } + listed.filter { $0.seasonNumber == 0 }
        let lastWatched = episodes.lastIndex { $0.userData.played && $0.seasonNumber != 0 } ?? -1
        return episodes.first { $0.userData.resumePosition != nil }
            ?? episodes.dropFirst(lastWatched + 1)
            .first { !$0.userData.played && $0.seasonNumber != 0 }
            ?? episodes.first { !$0.userData.played }
            ?? episodes.first
    }
}
