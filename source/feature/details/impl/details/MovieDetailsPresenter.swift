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

/// A length no time left can hold, for one that isn't known.
private let endless: Duration = .seconds(Int64(Int32.max))

/// A movie's or a show's details page: loads the item (with its versions, people and chapters), its
/// extras and similar titles together (and a show's episodes), showing the page as soon as the item
/// is there; keeps which version / audio / subtitles are picked, and runs the buttons. Play opens
/// the player (a show: its first episode); Trailer and extras play in the player, a YouTube trailer
/// opens in the YouTube app. A timed account only starts what fits in the time left, and gets
/// "Time's up" here too; once rewind is off (`rewindRefusal`) it can't start a title before its
/// resume point. Only the owner links a title's Common Sense page.
@Instantiable
public struct MovieDetailsPresenter: Presenter, Instantiable {
    @Forwarded private let arguments: DetailsArguments
    @Received private let signInManager: any SignInManager
    @Received private let libraryProviders: any LibraryProviders
    @Received private let catalogStore: any CatalogStore
    /// For linking a review by hand.
    @Received private let commonSenseProviders: any CommonSenseProviders
    private let phrases: any LoadingPhrases

    public init(
        arguments: DetailsArguments,
        signInManager: any SignInManager,
        libraryProviders: any LibraryProviders,
        catalogStore: any CatalogStore,
        commonSenseProviders: any CommonSenseProviders,
        phrases: any LoadingPhrases = DefaultLoadingPhrases(),
    ) {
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
        let kept = rememberRetained(key: session) { mutableStateOf(DetailsKept()) }
        let tracks = rememberRetained(key: session) { TrackPicks() }
        let attempt = rememberRetained { mutableStateOf(0) }
        // The shelves as last made, handed on while the page is the same.
        let made = rememberRetained(key: session) { DetailsMadeShelves() }
        // Shows up mid-visit if a background sync rates it.
        let rating = rememberAgeRating(
            catalogStore,
            baseUrl: graph?.active.baseUrl,
            itemId: itemId,
        )
        let time = rememberWatchTime(library?.watchClock, session: session, navigator: navigator)
        // Linking a review by hand changes its age for every profile: the owner's only.
        let canLinkReview = if case .owner = graph?.active { true } else { false }

        // The first time, the whole page. Coming back keeps it, and asks again only for what the
        // player may have changed (the resume point, watched).
        if let graph, let library {
            StartedEffect(
                DetailsLoad(
                    session: ObjectIdentifier(graph),
                    itemId: itemId,
                    attempt: attempt.value,
                )
            ) {
                await load(itemId, library: library.repository, kept: kept, tracks: tracks)
            }
            // so that Play need not wait for it
            StartedEffect(ObjectIdentifier(graph)) { _ = await library.repository.downloadSpeed() }
        }

        let eventSink = rememberEventSink { (event: MovieDetailsEvent) in
            self.handle(
                event,
                navigator: navigator,
                links: links,
                graph: graph,
                library: library,
                kept: kept,
                tracks: tracks,
                attempt: attempt,
                time: time,
                canShowCommonSense: rating.review != nil || canLinkReview,
                canLinkReview: canLinkReview,
            )
        }

        return Screen(
            self.stateOf(
                kept.value,
                picks: tracks.picks,
                accent: graph?.active.kind == .plex ? .plex : .jellyfin,
                rating: rating,
                canLinkReview: canLinkReview,
                timeUp: time.timeUp,
                made: made,
            ),
            eventSink,
        )
    }

    private func handle(
        _ event: MovieDetailsEvent,
        navigator: any Navigator,
        links: any ExternalLinks,
        graph: SessionGraph?,
        library: SessionLibrary?,
        kept: MutableState<DetailsKept>,
        tracks: TrackPicks,
        attempt: MutableState<Int>,
        time: WatchTime,
        canShowCommonSense: Bool,
        canLinkReview: Bool,
    ) {
        guard let graph, let library else {
            if case .backClicked = event { navigator.back() }
            return
        }
        switch event {
            case .itemClicked(let id):
                openSimilar(
                    id,
                    navigator: navigator,
                    clock: library.watchClock,
                    kept: kept,
                    minutesLeft: time.minutesLeft,
                )
            case .buttonClicked(let action):
                press(
                    action,
                    navigator: navigator,
                    links: links,
                    library: library,
                    kept: kept,
                    picks: tracks.picks,
                    minutesLeft: time.minutesLeft,
                )
            case .optionPicked(let setting, let id):
                guard let page = kept.value.page else { return }
                tracks.pick(page.item, setting, id, library: library.repository)
            case .cardClicked(let shelf, let index, let id):
                guard let page = kept.value.page,
                    let start = page.start(shelf, index: index, id: id, picks: tracks.picks)
                else { return }
                kept.value.notice = startIfItFits(
                    start,
                    navigator,
                    library.watchClock,
                    minutesLeft: time.minutesLeft,
                )
            case .overviewClicked, .sheetClosed, .linkAddressChanged, .commonSenseClicked:
                kept.value = kept.value.after(event, canShowCommonSense: canShowCommonSense)
            case .linkLookUpClicked: if canLinkReview { lookUpLink(graph: graph, kept: kept) }
            case .timeUpOk: time.confirmTimeUp()
            case .retryClicked:
                if kept.value.error != nil && kept.value.page == nil {
                    kept.value.error = nil
                    attempt.value += 1
                }
            case .backClicked: navigator.back()
        }
    }

    /// A similar title: a movie or show opens its own details page on top of this one.
    private func openSimilar(
        _ id: String,
        navigator: any Navigator,
        clock: any WatchClock,
        kept: MutableState<DetailsKept>,
        minutesLeft: Int?,
    ) {
        guard let media = kept.value.page?.similar.first(where: { $0.id == id }) else { return }
        switch media.type {
            case .movie, .series: navigator.push(TitleDetails(itemId: media.id))
            case .episode, .video:
                let start = DetailsStart(
                    id: media.id,
                    from: media.userData.resumePosition,
                    length: media.lengthLeft,
                )
                kept.value.notice = startIfItFits(
                    start,
                    navigator,
                    clock,
                    minutesLeft: minutesLeft,
                )
        }
    }

    /// A button under the overview.
    private func press(
        _ action: DetailsAction,
        navigator: any Navigator,
        links: any ExternalLinks,
        library: SessionLibrary,
        kept: MutableState<DetailsKept>,
        picks: Picks,
        minutesLeft: Int?,
    ) {
        guard let page = kept.value.page else { return }
        switch action {
            case .play, .restart:
                guard let start = page.start(picks, fromStart: action == .restart) else { return }
                kept.value.notice = startIfItFits(
                    start,
                    navigator,
                    library.watchClock,
                    minutesLeft: minutesLeft,
                )
            // An on-server trailer first (it plays in our player), else the first linked one
            // (YouTube's app).
            case .trailer:
                if let local = page.extras.first(where: { $0.kind == .trailer }) {
                    kept.value.notice = startIfItFits(
                        DetailsStart(extra: local),
                        navigator,
                        library.watchClock,
                        minutesLeft: minutesLeft,
                    )
                } else if let remote = page.item.remoteTrailers.first, !links.open(remote.url) {
                    kept.value.notice = "No app here can play the trailer"
                }
            // Both flip right away, and back if the server refuses.
            case .watched: toggleWatched(page.item, library: library.repository, kept: kept)
            case .favorite: toggleFavorite(page.item, library: library.repository, kept: kept)
            case .mediaInfo: kept.value.sheet = .mediaInfo
        }
    }

    /// The typed (or guessed) page is read in the background; the badge shows when it's in.
    private func lookUpLink(graph: SessionGraph, kept: MutableState<DetailsKept>) {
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

    private func stateOf(
        _ kept: DetailsKept,
        picks: Picks,
        accent: LoadingAccent,
        rating: AgeRating,
        canLinkReview: Bool,
        timeUp: EndReason?,
        made: DetailsMadeShelves,
    ) -> MovieDetailsState {
        let shown = kept.page
        var state = MovieDetailsState()
        if shown == nil && kept.error == nil {
            state.loadingMessage = self.phrases.message(.details, accent: accent)
        }
        state.error = kept.error
        state.filling = shown.map { !$0.pending.isEmpty } ?? false
        state.episodesLoading = shown?.pending.contains(.episodes) ?? false
        state.itemInfo = shown.map { itemInfoOf($0.item) }
        state.playback = playbackChoicesOf(
            versions: shown?.item.versions ?? [],
            versionId: picks.versionId,
            audioId: picks.audioId,
            subtitleId: picks.subtitleId,
        )
        state.actions = DetailsActions(
            buttons: shown.map { buttonsOf($0, favoritesSupported: kept.favoritesSupported) } ?? [],
            notice: kept.notice,
        )
        state.shelves = shown.map(made.shelves(of:)) ?? []
        if let shown {
            state.sheet = kept.openSheet(
                shown: shown,
                review: rating.review,
                canLinkReview: canLinkReview,
            )
        }
        state.commonSense = rating.review
        state.ownAge = rating.ownAge
        state.canLinkReview = canLinkReview
        state.timeUp = timeUp
        return state
    }

    @MainActor
    private func load(
        _ itemId: String,
        library: any LibraryRepository,
        kept: MutableState<DetailsKept>,
        tracks: TrackPicks,
    ) async {
        let loadDetails = LoadDetails(library: library)
        // A page left before all of it had come is loaded again.
        if let shown = kept.value.page, shown.pending.isEmpty {
            guard let now = await loadDetails.watching(itemId), !Task.isCancelled,
                var page = kept.value.page
            else { return }
            page.item.userData = now.userData
            page.episodes = now.episodes
            kept.value.page = page
            return
        }
        let failure = await loadDetails(itemId) { arrival in
            switch arrival {
                case .page(let page): show(page, kept: kept, tracks: tracks)
                case .part(let part): kept.value.page?.add(part)
            }
        }
        guard !Task.isCancelled, let failure, kept.value.page == nil else { return }
        kept.value.error = failure.message
    }

    /// The page as its item arrives. Over one already shown, that one's parts stay until they come
    /// again, and so do the picks.
    private func show(_ page: DetailsPage, kept: MutableState<DetailsKept>, tracks: TrackPicks) {
        var next = kept.value
        var shown = page
        if let old = next.page {
            if shown.pending.contains(.extras) { shown.extras = old.extras }
            if shown.pending.contains(.similar) { shown.similar = old.similar }
            if shown.pending.contains(.episodes) { shown.episodes = old.episodes }
        } else {
            tracks.start(page.picks)
        }
        next.page = shown
        next.error = nil
        kept.value = next
    }

    private func toggleWatched(
        _ item: MediaItem,
        library: any LibraryRepository,
        kept: MutableState<DetailsKept>,
    ) {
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

    private func toggleFavorite(
        _ item: MediaItem,
        library: any LibraryRepository,
        kept: MutableState<DetailsKept>,
    ) {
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
    private func startIfItFits(
        _ start: DetailsStart,
        _ navigator: any Navigator,
        _ clock: any WatchClock,
        minutesLeft: Int?,
    ) -> String? {
        if let refusal = rewindRefusal(
            clock.session,
            startMs: start.player.startMs,
            resume: start.resume,
        ) {
            return refusal
        }
        if !clock.fits(start.length ?? endless) {
            return doesntFitNote(start.length, minutesLeft: minutesLeft)
        }
        navigator.push(start.player)
        return nil
    }
}
