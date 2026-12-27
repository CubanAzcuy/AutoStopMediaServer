import DataLibraryApi
import SdkApi

/// A title's page as loaded. `picks`: what it starts with (the account's last ones, else the server's defaults).
struct DetailsPage: Equatable, Sendable {
    var item: MediaItem
    var picks: Picks
    var extras: [Extra]
    var similar: [MediaItem]
    /// A show's episodes, season by season; empty for a movie.
    var episodes: [MediaItem]

    /// A show's first episode, skipping specials (season 0) when there are others.
    var firstEpisode: MediaItem? { episodes.first { ($0.seasonNumber ?? 1) > 0 } ?? episodes.first }
}

/// What changes by watching: the user's state for the title (resume point, watched, favourite), and a show's episodes.
struct Watching: Equatable, Sendable {
    var userData: UserData
    var episodes: [MediaItem]
}

/// Loads a title's page.
struct LoadDetails: Sendable {
    let library: any LibraryRepository

    /// The item, its extras and similar titles, all at once (then a show's episodes). Only the item itself is needed: if the others fail,
    /// those shelves are just empty.
    func callAsFunction(_ itemId: String) async -> ApiResult<DetailsPage> {
        async let details = library.details(itemId: itemId)
        async let extras = library.extras(itemId: itemId)
        async let similar = library.similar(itemId: itemId)
        switch await details {
        case .error(let error): return .error(error)
        case .content(let item):
            // Picks that can't be read are the server's defaults.
            let choice = (try? await library.choice(itemId: item.id)) ?? nil
            return .content(DetailsPage(item: item, picks: choice.picksFor(item.versions), extras: await extras.contentOrNil ?? [],
                                        similar: await similar.contentOrNil ?? [], episodes: await episodesOf(item)))
        }
    }

    /// Only what watching changes, again; nil if it can't be loaded.
    func watching(_ itemId: String) async -> Watching? {
        guard let item = await library.details(itemId: itemId).contentOrNil else { return nil }
        return Watching(userData: item.userData, episodes: await episodesOf(item))
    }

    /// A show's episodes; none for a movie, or if they can't be loaded.
    private func episodesOf(_ item: MediaItem) async -> [MediaItem] {
        if item.type != .series { return [] }
        return await library.episodes(seriesId: item.id).contentOrNil ?? []
    }
}
