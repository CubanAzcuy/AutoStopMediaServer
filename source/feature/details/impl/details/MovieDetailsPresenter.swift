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
        let graph = rememberSignedIn(signInManager)
        let session = graph.map { ObjectIdentifier($0) }
        let library = graph.map { libraryProviders.library(for: $0) }
        let memory = self.rememberMemory(session: session)
        let kept = memory.kept
        let tracks = memory.tracks
        // Shows up mid-visit if a background sync rates it.
        let rating = rememberAgeRating(
            catalogStore,
            baseUrl: graph?.active.baseUrl,
            itemId: arguments.itemId,
        )
        let time = rememberWatchTime(library?.watchClock, session: session, navigator: navigator)
        let canLinkReview = ownerSignedIn(graph)

        if let graph, let library {
            self.LoadsPage(graph: graph, library: library.repository, memory: memory)
        }

        let eventSink = rememberEventSink { (event: MovieDetailsEvent) in
            DetailsEvents(
                navigator: navigator,
                links: arguments.links,
                graph: graph,
                library: library,
                commonSenseProviders: commonSenseProviders,
                memory: memory,
                time: time,
                canShowCommonSense: rating.review != nil || canLinkReview,
                canLinkReview: canLinkReview,
            )
            .handle(event)
        }

        return Screen(
            self.stateOf(
                kept.value,
                picks: tracks.picks,
                graph: graph,
                rating: rating,
                timeUp: time.timeUp,
                made: memory.made,
            ),
            eventSink,
        )
    }

    @Composable
    private func rememberMemory(session: ObjectIdentifier?) -> DetailsMemory {
        let kept = rememberRetained(key: session) { mutableStateOf(DetailsKept()) }
        let tracks = rememberRetained(key: session) { TrackPicks() }
        let attempt = rememberRetained { mutableStateOf(0) }
        let made = rememberRetained(key: session) { DetailsMadeShelves() }
        return DetailsMemory(kept: kept, tracks: tracks, attempt: attempt, made: made)
    }

    /// The first time, the whole page. Coming back keeps it, and asks again only for what the
    /// player may have changed (the resume point, watched).
    @Composable
    private func LoadsPage(
        graph: SessionGraph,
        library: any LibraryRepository,
        memory: DetailsMemory,
    ) {
        let itemId = arguments.itemId
        StartedEffect(
            DetailsLoad(
                session: ObjectIdentifier(graph),
                itemId: itemId,
                attempt: memory.attempt.value,
            )
        ) {
            await loadPage(itemId, library: library, kept: memory.kept, tracks: memory.tracks)
        }
        // so that Play need not wait for it
        StartedEffect(ObjectIdentifier(graph)) { _ = await library.downloadSpeed() }
    }

    private func stateOf(
        _ kept: DetailsKept,
        picks: Picks,
        graph: SessionGraph?,
        rating: AgeRating,
        timeUp: EndReason?,
        made: DetailsMadeShelves,
    ) -> MovieDetailsState {
        let shown = kept.page
        let canLinkReview = ownerSignedIn(graph)
        var state = MovieDetailsState()
        if shown == nil && kept.error == nil {
            let accent: LoadingAccent = graph?.active.kind == .plex ? .plex : .jellyfin
            state.loadingMessage = self.phrases.message(.details, accent: accent)
        }
        state.error = kept.error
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
        if let shown {
            state.show(shown, shelves: made.shelves(of: shown))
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

    /// Linking a review by hand changes its age for every profile: the owner's only.
    private func ownerSignedIn(_ graph: SessionGraph?) -> Bool {
        if case .owner = graph?.active { true } else { false }
    }
}

extension MovieDetailsState {
    /// What comes from the page itself.
    fileprivate mutating func show(_ page: DetailsPage, shelves: [DetailsShelfRow]) {
        filling = !page.pending.isEmpty
        episodesLoading = page.pending.contains(.episodes)
        itemInfo = itemInfoOf(page.item)
        self.shelves = shelves
    }
}
