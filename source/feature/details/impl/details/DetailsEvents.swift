import CoreBasics
import CoreNavigation
import CorePresenter
import CoreStorageApi
import CoreUILogic
import DataLibraryApi
import FeatureDetailsApi
import FeatureMainApi
import FeaturePlayerApi
import IntegrationsCommonSenseApi
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// A length no time left can hold, for one that isn't known.
private let endless: Duration = .seconds(Int64(Int32.max))

/// What the details presenter keeps between compositions.
struct DetailsMemory {
    let kept: MutableState<DetailsKept>
    let tracks: TrackPicks
    let attempt: MutableState<Int>
    /// The shelves as last made, handed on while the page is the same.
    let made: DetailsMadeShelves
}

/// The page's buttons and cards, as things are when one is pressed.
struct DetailsEvents {
    let navigator: any Navigator
    let links: any ExternalLinks
    let graph: SessionGraph?
    let library: SessionLibrary?
    let commonSenseProviders: any CommonSenseProviders
    let memory: DetailsMemory
    let time: WatchTime
    let canShowCommonSense: Bool
    let canLinkReview: Bool

    private var kept: MutableState<DetailsKept> { memory.kept }

    // swiftlint:disable:next cyclomatic_complexity - a case an event, none unhandled
    func handle(_ event: MovieDetailsEvent) {
        guard let graph, let library else {
            if case .backClicked = event { navigator.back() }
            return
        }
        switch event {
            case .itemClicked(let id): openSimilar(id, clock: library.watchClock)
            case .buttonClicked(let action): press(action, library: library)
            case .optionPicked(let setting, let id):
                guard let page = kept.value.page else { return }
                memory.tracks.pick(page.item, setting, id, library: library.repository)
            case .cardClicked(let shelf, let index, let id):
                open(card: id, at: index, on: shelf, clock: library.watchClock)
            case .overviewClicked, .sheetClosed, .linkAddressChanged, .commonSenseClicked:
                kept.value = kept.value.after(event, canShowCommonSense: canShowCommonSense)
            case .linkLookUpClicked: if canLinkReview { lookUpLink(graph: graph) }
            case .timeUpOk: time.confirmTimeUp()
            case .retryClicked: retry()
            case .backClicked: navigator.back()
        }
    }

    private func open(
        card id: String,
        at index: Int,
        on shelf: DetailsShelf,
        clock: any WatchClock,
    ) {
        guard let page = kept.value.page,
            let start = page.start(shelf, index: index, id: id, picks: memory.tracks.picks)
        else { return }
        kept.value.notice = startIfItFits(start, clock)
    }

    private func retry() {
        if kept.value.error != nil && kept.value.page == nil {
            kept.value.error = nil
            memory.attempt.value += 1
        }
    }

    /// A similar title: a movie or show opens its own details page on top of this one.
    private func openSimilar(_ id: String, clock: any WatchClock) {
        guard let media = kept.value.page?.similar.first(where: { $0.id == id }) else { return }
        switch media.type {
            case .movie, .series: navigator.push(TitleDetails(itemId: media.id))
            case .episode, .video:
                let start = DetailsStart(
                    id: media.id,
                    from: media.userData.resumePosition,
                    length: media.lengthLeft,
                )
                kept.value.notice = startIfItFits(start, clock)
        }
    }

    /// A button under the overview.
    private func press(_ action: DetailsAction, library: SessionLibrary) {
        guard let page = kept.value.page else { return }
        switch action {
            case .play, .restart:
                guard let start = page.start(memory.tracks.picks, fromStart: action == .restart)
                else { return }
                kept.value.notice = startIfItFits(start, library.watchClock)
            case .trailer: playTrailer(page, clock: library.watchClock)
            // Both flip right away, and back if the server refuses.
            case .watched: toggleWatched(page.item, library: library.repository)
            case .favorite: toggleFavorite(page.item, library: library.repository)
            case .mediaInfo: kept.value.sheet = .mediaInfo
        }
    }

    /// An on-server trailer first (it plays in our player), else the first linked one (YouTube's
    /// app).
    private func playTrailer(_ page: DetailsPage, clock: any WatchClock) {
        if let local = page.extras.first(where: { $0.kind == .trailer }) {
            kept.value.notice = startIfItFits(DetailsStart(extra: local), clock)
        } else if let remote = page.item.remoteTrailers.first, !links.open(remote.url) {
            kept.value.notice = "No app here can play the trailer"
        }
    }

    /// The typed (or guessed) page is read in the background; the badge shows when it's in.
    private func lookUpLink(graph: SessionGraph) {
        guard let page = kept.value.page else { return }
        let address = (kept.value.linkAddress ?? page.guessedPage)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let isReview = isCommonSenseReviewUrl(address)
        if isReview {
            commonSenseProviders.commonSense(for: graph).sync
                .linkPage(itemId: page.item.id, pageUrl: address)
        }
        kept.value.linkNotice =
            isReview
            ? "Looking it up in the background: the rating shows here when it's in (a few minutes)"
            : "That isn't a Common Sense review address (…/movie-reviews/… or …/tv-reviews/…)"
    }

    private func toggleWatched(_ item: MediaItem, library: any LibraryRepository) {
        let kept = kept
        let played = !item.userData.played
        var next = kept.value
        next.changeUserData { $0.played = played }
        next.notice = nil
        kept.value = next
        Task { @MainActor in
            if case .error = await library.setPlayed(itemId: item.id, played: played) {
                var back = kept.value
                back.changeUserData { $0.played = !played }
                back.notice = "Couldn't mark as \(played ? "watched" : "unwatched")"
                kept.value = back
            }
        }
    }

    private func toggleFavorite(_ item: MediaItem, library: any LibraryRepository) {
        let kept = kept
        let favorite = !item.userData.isFavorite
        var next = kept.value
        next.changeUserData { $0.isFavorite = favorite }
        next.notice = nil
        kept.value = next
        Task { @MainActor in
            guard
                case .error(let error) = await library.setFavorite(
                    itemId: item.id,
                    favorite: favorite,
                )
            else { return }
            var back = kept.value
            back.changeUserData { $0.isFavorite = !favorite }
            // Hidden if the server has none.
            if case .notSupported = error {
                back.favoritesSupported = false
            } else {
                back.notice = "Couldn't update favourites"
            }
            kept.value = back
        }
    }

    /// Plays `start` if it fits in the time left and doesn't go back while rewind is off; if not,
    /// returns why.
    private func startIfItFits(_ start: DetailsStart, _ clock: any WatchClock) -> String? {
        if let refusal = rewindRefusal(
            clock.session,
            startMs: start.player.startMs,
            resume: start.resume,
        ) {
            return refusal
        }
        if !clock.fits(start.length ?? endless) {
            return doesntFitNote(start.length, minutesLeft: time.minutesLeft)
        }
        navigator.push(start.player)
        return nil
    }
}
