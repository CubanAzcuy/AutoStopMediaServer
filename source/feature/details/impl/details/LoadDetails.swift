import DataLibraryApi
import SdkApi

/// A title's page as loaded. `picks`: what it starts with (the account's last ones, else the
/// server's defaults).
struct DetailsPage: Equatable, Sendable {
    var item: MediaItem
    var picks: Picks
    var extras: [Extra]
    var similar: [MediaItem]
    /// A show's episodes, season by season; empty for a movie.
    var episodes: [MediaItem]
    /// What is still on its way.
    var pending: Set<DetailsPiece> = []

    /// A show's first episode, skipping specials (season 0) when there are others.
    var firstEpisode: MediaItem? { episodes.first { ($0.seasonNumber ?? 1) > 0 } ?? episodes.first }

    mutating func add(_ part: DetailsPart) {
        switch part {
            case .extras(let found):
                extras = found
                pending.remove(.extras)
            case .similar(let found):
                similar = found
                pending.remove(.similar)
            case .episodes(let found):
                episodes = found
                pending.remove(.episodes)
        }
    }
}

/// What a page has besides its item, which may come after it.
enum DetailsPiece: Hashable, Sendable { case extras, similar, episodes }

/// One of those, loaded.
enum DetailsPart: Sendable {
    case extras([Extra])
    case similar([MediaItem])
    case episodes([MediaItem])
}

/// What a load hands over: first the page, as soon as the item is there, then each part that was
/// still on its way.
enum DetailsArrival: Sendable {
    case page(DetailsPage)
    case part(DetailsPart)
}

/// What one of a load's requests came to.
private enum DetailsAnswer: Sendable {
    case item(MediaItem, Picks)
    case failed(ApiError)
    case part(DetailsPart)
}

/// What changes by watching: the user's state for the title (resume point, watched, favourite), and
/// a show's episodes.
struct Watching: Equatable, Sendable {
    var userData: UserData
    var episodes: [MediaItem]
}

/// Loads a title's page.
struct LoadDetails: Sendable {
    let library: any LibraryRepository

    /// The item, its extras and similar titles, all asked at once (a show's episodes after the
    /// item). The page is handed over as soon as the item is there, with what else has come by
    /// then; the rest follows. Only the item itself is needed: if the others fail, those shelves
    /// are just empty. Returns why the item couldn't be loaded, else nil.
    @MainActor
    func callAsFunction(_ itemId: String, arrived: (DetailsArrival) -> Void) async -> ApiError? {
        await withTaskGroup(of: DetailsAnswer.self, returning: ApiError?.self) { group in
            group.addTask { await itemAnswer(itemId) }
            group.addTask {
                .part(.extras(await library.extras(itemId: itemId).contentOrNil ?? []))
            }
            group.addTask {
                .part(.similar(await library.similar(itemId: itemId).contentOrNil ?? []))
            }
            var early: [DetailsPart] = []
            var shown = false
            while let answer = await group.next() {
                if Task.isCancelled { break }
                switch answer {
                    case .failed(let error):
                        group.cancelAll()
                        return error
                    case .item(let item, let picks):
                        var page = DetailsPage(
                            item: item,
                            picks: picks,
                            extras: [],
                            similar: [],
                            episodes: [],
                            pending: [.extras, .similar],
                        )
                        if item.type == .series {
                            page.pending.insert(.episodes)
                            group.addTask { .part(.episodes(await episodesOf(item))) }
                        }
                        for part in early { page.add(part) }
                        shown = true
                        arrived(.page(page))
                    case .part(let part):
                        if shown { arrived(.part(part)) } else { early.append(part) }
                }
            }
            return nil
        }
    }

    private func itemAnswer(_ itemId: String) async -> DetailsAnswer {
        switch await library.details(itemId: itemId) {
            case .error(let error): return .failed(error)
            case .content(let item):
                // Picks that can't be read are the server's defaults.
                let choice = (try? await library.choice(itemId: item.id)) ?? nil
                return .item(item, choice.picksFor(item.versions))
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
