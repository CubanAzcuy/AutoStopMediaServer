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
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// What a title's page is opened with: the title, and how links out of the app are opened.
public struct DetailsArguments {
    public var itemId: String
    public var links: any ExternalLinks

    public init(itemId: String, links: any ExternalLinks) {
        self.itemId = itemId
        self.links = links
    }
}

/// The sheet open over the page. Common Sense: its breakdown, or without a review yet, linking its page.
private enum OpenSheet: Equatable { case overview, mediaInfo, commonSense }

/// What the page keeps.
private struct Kept: Equatable {
    var page: DetailsPage?
    var error: String?
    var notice: String?
    /// Turns false if the server says it has none (Plex).
    var favoritesSupported = true
    var sheet: OpenSheet?
    /// The address being typed to link its page by hand (nil: not started, use the guess).
    var linkAddress: String?
    var linkNotice: String?

    mutating func changeUserData(_ change: (inout UserData) -> Void) {
        guard var page else { return }
        change(&page.item.userData)
        self.page = page
    }
}

/// One load of the page: of whose session, which title, and the how-many-th try.
private struct Load: Hashable {
    var session: ObjectIdentifier
    var itemId: String
    var attempt: Int
}

/// Something to play: the `player` for it, how long it has to go (`length`; nil: unknown), and where the title stopped before (`resume`; nil:
/// nowhere to go back from).
private struct Start {
    var player: TitlePlayer
    var length: Duration?
    var resume: Duration?
}

/// A length no time left can hold, for one that isn't known.
private let endless: Duration = .seconds(Int64(Int32.max))

/// A movie's or a show's details page: loads the item (with its versions, people and chapters), its extras and similar titles together (and a
/// show's episodes), keeps which version / audio / subtitles are picked, and runs the buttons. Play opens the player (a show: its first
/// episode); Trailer and extras play in the player, a YouTube trailer opens in the YouTube app. A timed account only starts what fits in the
/// time left, and gets "Time's up" here too; once rewind is off (`rewindRefusal`) it can't start a title before its resume point. Only the
/// owner links a title's Common Sense page.
@Instantiable
public struct MovieDetailsPresenter: Presenter, Instantiable {
    @Forwarded private let arguments: DetailsArguments
    @Received private let signInManager: any SignInManager
    @Received private let libraryProviders: any LibraryProviders
    @Received private let catalogStore: any CatalogStore
    /// For linking a review by hand.
    @Received private let commonSenseProviders: any CommonSenseProviders
    private let phrases: any LoadingPhrases

    public init(arguments: DetailsArguments, signInManager: any SignInManager, libraryProviders: any LibraryProviders,
                catalogStore: any CatalogStore, commonSenseProviders: any CommonSenseProviders,
                phrases: any LoadingPhrases = DefaultLoadingPhrases()) {
        self.arguments = arguments
        self.signInManager = signInManager
        self.libraryProviders = libraryProviders
        self.catalogStore = catalogStore
        self.commonSenseProviders = commonSenseProviders
        self.phrases = phrases
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<MovieDetailsState, MovieDetailsEvent> {
        let itemId = arguments.itemId
        let links = arguments.links
        let graph = rememberSignedIn(signInManager)
        let session = graph.map { ObjectIdentifier($0) }
        let library = graph.map { libraryProviders.library(for: $0) }
        let kept = rememberRetained(key: session) { mutableStateOf(Kept()) }
        let tracks = rememberRetained(key: session) { TrackPicks() }
        let attempt = rememberRetained { mutableStateOf(0) }
        // Shows up mid-visit if a background sync rates it.
        let rating = rememberAgeRating(catalogStore, baseUrl: graph?.active.baseUrl, itemId: itemId)
        let time = rememberWatchTime(library?.watchClock, session: session, navigator: navigator)
        // Linking a review by hand changes its age for every profile: the owner's only.
        let isOwner = if case .owner = graph?.active { true } else { false }
        let canLinkReview = isOwner

        // The first time, the whole page. Coming back keeps it, and asks again only for what the player may have changed (the resume point,
        // watched).
        if let graph, let library {
            StartedEffect(Load(session: ObjectIdentifier(graph), itemId: itemId, attempt: attempt.value)) {
                await load(itemId, library: library.repository, kept: kept, tracks: tracks)
            }
            // So that Play need not wait for it (see `LibraryApi.downloadSpeed`).
            StartedEffect(ObjectIdentifier(graph)) { _ = await library.repository.downloadSpeed() }
        }

        let eventSink = rememberEventSink { (event: MovieDetailsEvent) in
            guard let graph, let library else {
                if case .backClicked = event { navigator.back() }
                return
            }
            switch event {
            // A similar title: a movie or show opens its own details page on top of this one.
            case .itemClicked(let id):
                guard let media = kept.value.page?.similar.first(where: { $0.id == id }) else { return }
                switch media.type {
                case .movie, .series: navigator.push(TitleDetails(itemId: media.id))
                case .episode, .video:
                    let start = Start(player: playerFor(media.id, from: media.userData.resumePosition), length: media.lengthLeft)
                    kept.value.notice = startIfItFits(start, navigator, library.watchClock, minutesLeft: time.minutesLeft)
                }
            case .buttonClicked(let action):
                guard let page = kept.value.page else { return }
                switch action {
                case .play, .restart:
                    guard let start = startOf(page, tracks.picks, fromStart: action == .restart) else { return }
                    kept.value.notice = startIfItFits(start, navigator, library.watchClock, minutesLeft: time.minutesLeft)
                // An on-server trailer first (it plays in our player), else the first linked one (YouTube's app).
                case .trailer:
                    if let local = page.extras.first(where: { $0.kind == .trailer }) {
                        kept.value.notice = startIfItFits(startOf(local), navigator, library.watchClock, minutesLeft: time.minutesLeft)
                    } else if let remote = page.item.remoteTrailers.first, !links.open(remote.url) {
                        kept.value.notice = "No app here can play the trailer"
                    }
                // Both flip right away, and back if the server refuses.
                case .watched: toggleWatched(page.item, library: library.repository, kept: kept)
                case .favorite: toggleFavorite(page.item, library: library.repository, kept: kept)
                case .mediaInfo: kept.value.sheet = .mediaInfo
                }
            case .optionPicked(let setting, let id):
                guard let page = kept.value.page else { return }
                tracks.pick(page.item, setting, id, library: library.repository)
            case .cardClicked(let shelf, let index, let id):
                guard let page = kept.value.page, let start = startOf(shelf, index: index, id: id, page, tracks.picks) else { return }
                kept.value.notice = startIfItFits(start, navigator, library.watchClock, minutesLeft: time.minutesLeft)
            case .overviewClicked: kept.value.sheet = .overview
            case .commonSenseClicked:
                if rating.review != nil || canLinkReview {
                    var next = kept.value
                    next.sheet = .commonSense
                    next.linkNotice = nil
                    kept.value = next
                }
            case .sheetClosed: kept.value.sheet = nil
            case .linkAddressChanged(let address):
                var next = kept.value
                next.linkAddress = address
                next.linkNotice = nil
                kept.value = next
            // The typed (or guessed) page is read in the background; the badge shows when it's in.
            case .linkLookUpClicked:
                guard canLinkReview, let page = kept.value.page else { return }
                let address = (kept.value.linkAddress ?? guessedPage(page.item)).trimmingCharacters(in: .whitespacesAndNewlines)
                let isReview = isCommonSenseReviewUrl(address)
                if isReview { commonSenseProviders.commonSense(for: graph).sync.linkPage(itemId: page.item.id, pageUrl: address) }
                kept.value.linkNotice = isReview
                    ? "Looking it up in the background: the rating shows here when it's in (a few minutes)"
                    : "That isn't a Common Sense review address (…/movie-reviews/… or …/tv-reviews/…)"
            case .timeUpOk: time.confirmTimeUp()
            case .retryClicked:
                if kept.value.error != nil && kept.value.page == nil {
                    kept.value.error = nil
                    attempt.value += 1
                }
            case .backClicked: navigator.back()
            }
        }

        let shown = kept.value.page
        let picks = tracks.picks
        var state = MovieDetailsState()
        if shown == nil && kept.value.error == nil {
            state.loadingMessage = phrases.message(.details, accent: graph?.active.kind == .plex ? .plex : .jellyfin)
        }
        state.error = kept.value.error
        state.itemInfo = shown.map { itemInfoOf($0.item) }
        state.playback = playbackChoicesOf(versions: shown?.item.versions ?? [], versionId: picks.versionId, audioId: picks.audioId,
                                           subtitleId: picks.subtitleId)
        state.actions = DetailsActions(buttons: shown.map { buttonsOf($0, favoritesSupported: kept.value.favoritesSupported) } ?? [],
                                       notice: kept.value.notice)
        state.shelves = shown.map(shelvesOf) ?? []
        if let shown { state.sheet = sheetOf(kept.value, shown: shown, review: rating.review, canLinkReview: canLinkReview) }
        state.commonSense = rating.review
        state.ownAge = rating.ownAge
        state.canLinkReview = canLinkReview
        state.timeUp = time.timeUp
        return Screen(state, eventSink)
    }

    @MainActor
    private func load(_ itemId: String, library: any LibraryRepository, kept: MutableState<Kept>, tracks: TrackPicks) async {
        let loadDetails = LoadDetails(library: library)
        if kept.value.page != nil {
            guard let now = await loadDetails.watching(itemId), !Task.isCancelled, var page = kept.value.page else { return }
            page.item.userData = now.userData
            page.episodes = now.episodes
            kept.value.page = page
            return
        }
        let loaded = await loadDetails(itemId)
        guard !Task.isCancelled else { return }
        switch loaded {
        case .error(let error): kept.value.error = error.message
        case .content(let page):
            tracks.start(page.picks)
            var next = kept.value
            next.page = page
            next.error = nil
            kept.value = next
        }
    }

    private func sheetOf(_ kept: Kept, shown: DetailsPage, review: CommonSenseReview?, canLinkReview: Bool) -> DetailsSheet? {
        switch kept.sheet {
        case nil: nil
        case .overview: .overview
        case .mediaInfo: .mediaInfo
        case .commonSense:
            if let review {
                .commonSense(review)
            } else if canLinkReview {
                .linkPage(address: kept.linkAddress ?? guessedPage(shown.item), notice: kept.linkNotice)
            } else {
                nil
            }
        }
    }

    private func toggleWatched(_ item: MediaItem, library: any LibraryRepository, kept: MutableState<Kept>) {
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

    private func toggleFavorite(_ item: MediaItem, library: any LibraryRepository, kept: MutableState<Kept>) {
        let favorite = !item.userData.isFavorite
        var next = kept.value
        next.changeUserData { $0.isFavorite = favorite }
        next.notice = nil
        kept.value = next
        Task { @MainActor in
            guard case .error(let error) = await library.setFavorite(itemId: item.id, favorite: favorite) else { return }
            var back = kept.value
            back.changeUserData { $0.isFavorite = !favorite }
            // Hidden if the server has none.
            if case .notSupported = error { back.favoritesSupported = false } else { back.notice = "Couldn't update favourites" }
            kept.value = back
        }
    }

    /// Plays `start` if it fits in the time left and doesn't go back while rewind is off; if not, returns why.
    private func startIfItFits(_ start: Start, _ navigator: any Navigator, _ clock: any WatchClock, minutesLeft: Int?) -> String? {
        if let refusal = rewindRefusal(clock.session, startMs: start.player.startMs, resume: start.resume) { return refusal }
        if !clock.fits(start.length ?? endless) { return doesntFitNote(start.length, minutesLeft: minutesLeft) }
        navigator.push(start.player)
        return nil
    }

    /// The page's title: from the resume point unless `fromStart`. A show plays its first episode (not a special).
    private func startOf(_ page: DetailsPage, _ picks: Picks, fromStart: Bool) -> Start? {
        if page.item.type != .series {
            let from = fromStart ? nil : page.item.userData.resumePosition
            return Start(player: playerFor(page.item, picks, from: from), length: page.item.lengthFrom(from),
                         resume: page.item.userData.resumePosition)
        }
        guard let first = page.firstEpisode else { return nil }
        let from = fromStart ? nil : first.userData.resumePosition
        return Start(player: playerFor(first.id, from: from), length: first.lengthFrom(from), resume: first.userData.resumePosition)
    }

    /// What a card plays, or nil if it doesn't play.
    private func startOf(_ shelf: DetailsShelf, index: Int, id: String, _ page: DetailsPage, _ picks: Picks) -> Start? {
        switch shelf {
        case .episodes:
            return page.episodes.first { $0.id == id }.map { episode in
                Start(player: playerFor(episode.id, from: episode.userData.resumePosition),
                      length: episode.lengthFrom(episode.userData.resumePosition))
            }
        case .chapters:
            guard page.item.chapters.indices.contains(index) else { return nil }
            let chapter = page.item.chapters[index]
            return Start(player: playerFor(page.item, picks, from: chapter.start), length: page.item.lengthFrom(chapter.start),
                         resume: page.item.userData.resumePosition)
        case .extras: return page.extras.first { $0.id == id }.map(startOf)
        // No person screen yet.
        case .castAndCrew: return nil
        case .moreLikeThis: return nil      // itemClicked
        }
    }

    /// A trailer or another bonus video.
    private func startOf(_ extra: Extra) -> Start {
        Start(player: playerFor(extra.id), length: extra.runtime.flatMap { $0 > .zero ? $0 : nil })
    }

    /// With the picked version, audio and subtitles, at `from` (nil: the start).
    private func playerFor(_ item: MediaItem, _ picks: Picks, from: Duration?) -> TitlePlayer {
        TitlePlayer(itemId: item.id, startMs: from?.milliseconds ?? 0, versionId: picks.versionId, audioId: picks.audioId,
                    subtitleId: picks.subtitleId, fromDetails: true)
    }

    /// An episode, a trailer or an extra, with the server's default tracks, at `from`.
    private func playerFor(_ id: String, from: Duration? = nil) -> TitlePlayer {
        TitlePlayer(itemId: id, startMs: from?.milliseconds ?? 0, fromDetails: true)
    }

    /// The likeliest review page for `item`, to start the address from.
    private func guessedPage(_ item: MediaItem) -> String { commonSenseReviewUrl(item.name, show: item.type == .series) }
}
