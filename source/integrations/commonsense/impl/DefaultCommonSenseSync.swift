import CoreStorageApi
import DataLibraryApi
import IntegrationsCommonSenseApi
import SdkApi
import SdkSession

/// `CommonSenseSync` for the signed-in user. Starting it loads their movies and shows (the
/// LibraryRepository saves the owner's lists), then does the slow part, the Common Sense lookups,
/// in the background (`CommonSenseWorker`): ratings appear as they're saved, and `progress`
/// follows.
///
/// Only the owner changes ratings (a sub account shares the owner's server user, so anything it
/// saved would count for everyone): for a sub account, `start`, `resume` and `linkPage` do nothing.
struct DefaultCommonSenseSync: CommonSenseSync {
    let library: any LibraryRepository
    /// Who's signed in, where.
    let active: AccountSession
    let queue: CommonSenseWorkQueue

    private var owner: LibraryOwner? {
        active.user.map { LibraryOwner(baseUrl: active.baseUrl, userId: $0.id) }
    }

    /// The owner, when it is them who's signed in.
    private var changer: LibraryOwner? {
        if case .owner = active { owner } else { nil }
    }

    var progress: SyncProgress {
        owner.map { queue.progress($0).value } ?? .failed(reason: "not signed in as a user")
    }

    func observeProgress() -> AsyncStream<SyncProgress> {
        owner.map { queue.progress($0).values } ?? StateHolder(progress).values
    }

    func start() {
        guard let changer else { return }
        queue.start(changer) { [library] in
            for type in [LibraryType.movies, LibraryType.shows] {
                if case .error(let error) = await library.fetchAll(type: type) {
                    return error.message
                }
            }
            return nil
        }
    }

    func resume() {
        if let changer { queue.resume(changer) }
    }

    func linkPage(itemId: String, pageUrl: String) {
        guard let changer, let page = normalizedReviewUrl(pageUrl) else { return }
        queue.linkPage(changer, itemId: itemId, pageUrl: page)
    }

    func pageLookup(itemId: String) -> AsyncStream<PageLookup> {
        owner.map { queue.pageLookup($0, itemId: itemId).values }
            ?? StateHolder(PageLookup.none).values
    }
}

/// A movie's year may differ by this much: Common Sense gives the US release (anime, foreign
/// films).
private let movieYearSlack = 2

extension CommonSenseMatch {
    /// Whether this review, found by searching for `query`, is `item`'s: the same title, and it
    /// `fits`.
    func isFor(_ item: CatalogItem) -> Bool {
        query.lowercased() == item.title.lowercased() && review.fits(item)
    }
}

extension CommonSenseReview {
    /// Whether the review's year and kind fit `item` (any title: a page found for it may use
    /// another, like its US title):
    /// - a show: any year (Common Sense dates a show by its US run: Dragon Ball 1986 is its 1995).
    /// - a movie: a movie review within `movieYearSlack` years (further apart is usually another
    ///   film of the same name: Ghost in the Shell 1995 vs 2017), or a TV review of the same year
    ///   (a TV movie: Mr. Monk's Last Case).
    func fits(_ item: CatalogItem) -> Bool {
        let yearGap = year.flatMap { reviewYear in item.year.map { abs(reviewYear - $0) } } ?? 0
        return switch item.kind {
            case .show: mediaType != "movie"
            case .movie: mediaType == "tv" ? yearGap == 0 : yearGap <= movieYearSlack
        }
    }
}
