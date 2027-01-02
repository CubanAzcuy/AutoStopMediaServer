import CoreNavigation
import CorePresenter
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import FeatureSearchApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime

/// The Home tab: the spotlight and the shelves, or the grid look's one grid.
@Instantiable
public struct HomePresenter: Presenter, Instantiable {
    @Received private let signInManager: any SignInManager
    @Received private let libraryProviders: any LibraryProviders
    private let phrases: any LoadingPhrases

    public init(
        signInManager: any SignInManager,
        libraryProviders: any LibraryProviders,
        phrases: any LoadingPhrases = DefaultLoadingPhrases(),
    ) {
        self.signInManager = signInManager
        self.libraryProviders = libraryProviders
        self.phrases = phrases
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<HomeState, HomeEvent> {
        let graph = rememberSignedIn(signInManager)
        let session = graph.map { ObjectIdentifier($0) }
        let library = graph.map { libraryProviders.library(for: $0) }
        let feed = rememberRetained(key: session) { mutableStateOf(HomeFeed?.none) }
        let error = rememberRetained(key: session) { mutableStateOf(String?.none) }
        let attempt = rememberRetained { mutableStateOf(0) }
        // The cards as last made, handed on while what they're made from is the same.
        let made = rememberRetained(key: session) { HomeMadeCards() }
        // Why OK on a title didn't play it.
        let notice = remember(session) { mutableStateOf(String?.none) }
        // The player's been asked for and Home hasn't been back since: another OK doesn't open a
        // second one.
        let playerAsked = remember { mutableStateOf(false) }
        StartedEffect(0) { playerAsked.value = false }
        let watchTime = rememberWatchTime(
            library?.watchClock,
            session: session,
            navigator: navigator,
        )

        if let graph, let library {
            let load = HomeLoad(session: ObjectIdentifier(graph), attempt: attempt.value)
            let timed = watchTime.timed
            // The grid (what was watched is swapped) and a timed account (what fits has changed)
            // load every time Home is shown; everyone else once, so coming back keeps what it
            // loaded.
            if graph.active.isGrid || timed {
                StartedEffect(load) {
                    await reload(graph.active, library, timed: timed, feed: feed, error: error)
                }
            } else {
                StartedOnceEffect(load) {
                    await reload(graph.active, library, timed: timed, feed: feed, error: error)
                }
            }
        }

        let eventSink = rememberEventSink { (event: HomeEvent) in
            switch event {
                case .itemClicked(let itemId):
                    guard let graph, let library, let item = feed.value?.item(itemId) else {
                        return
                    }
                    let destination = destinationOf(item, active: graph.active)
                    if !(destination is TitlePlayer) {
                        navigator.push(destination)
                    } else if !library.watchClock.fitsNow(item) {
                        // A faded poster says why instead of playing.
                        notice.value = cantPlayNote(item)
                    } else if !playerAsked.value {
                        playerAsked.value = true
                        navigator.push(destination)
                    }
                case .retryClicked:
                    if error.value != nil {
                        error.value = nil
                        attempt.value += 1
                    }
                case .noticeClosed: notice.value = nil
                case .searchClicked: navigator.push(GridSearch())
                case .timeUpOk: watchTime.confirmTimeUp()
            }
        }

        return Screen(
            HomeState(
                stage: stageOf(
                    feed.value,
                    error: error.value,
                    kind: graph?.active.kind,
                    clock: library?.watchClock,
                    made: made,
                ),
                notice: notice.value,
                timeUp: watchTime.timeUp?.timeUpMessage,
            ),
            eventSink,
        )
    }

    @MainActor
    private func reload(
        _ active: AccountSession,
        _ library: SessionLibrary,
        timed: Bool,
        feed: MutableState<HomeFeed?>,
        error: MutableState<String?>,
    ) async {
        let loadHomeFeed = LoadHomeFeed(
            active: active,
            library: library.repository,
            clock: library.watchClock,
        )
        let loaded = await loadHomeFeed(shown: feed.value)
        guard !Task.isCancelled else { return }
        switch loaded {
            // A failed reload leaves what's on screen.
            case .error(let failure):
                if feed.value == nil { error.value = failure.message }
            case .content(let found):
                feed.value = found
                error.value = nil
                // Nothing can play in the time left: it's as good as up.
                if timed && found.isEmpty { library.watchClock.nothingFits() }
        }
    }

    private func stageOf(
        _ feed: HomeFeed?,
        error: String?,
        kind: ServerKind?,
        clock: (any WatchClock)?,
        made: HomeMadeCards,
    ) -> HomeStage {
        guard let feed else {
            if let error { return .failed(error) }
            return .loading(phrases.message(.home, accent: kind == .plex ? .plex : .jellyfin))
        }
        // Which titles of the grid can play now; the rows don't say.
        var available: [Bool] = []
        if case .grid(let items) = feed { available = items.map { clock?.fitsNow($0) ?? true } }
        if let stage = made.stage, made.feed == feed, made.available == available { return stage }
        let stage: HomeStage =
            switch feed {
                case .rows(let spotlight, let shelves):
                    .rows(
                        spotlight: spotlight.map(shelfCardOf).oncePerTitle(),
                        shelves: shelves.map {
                            HomeShelf(
                                key: $0.key,
                                title: titleOf($0.key),
                                cards: $0.items.map(shelfCardOf).oncePerTitle(),
                            )
                        },
                    )
                case .grid(let items):
                    .grid(
                        zip(items, available).map { gridCardOf($0, available: $1) }.oncePerTitle()
                    )
            }
        made.feed = feed
        made.available = available
        made.stage = stage
        return stage
    }

    private func titleOf(_ key: ShelfKey) -> String {
        switch key {
            case .continueWatching: "Continue watching"
            case .latest: "Recently added"
            case .tv: "TV"
            case .movies: "Movies"
        }
    }

    /// Where OK on `item` goes: a movie or show to its details page; an episode (or another video)
    /// plays from where it stopped. The grid plays everything; the simple look opens everything's
    /// overview (episodes too).
    private func destinationOf(_ item: MediaItem, active: AccountSession) -> any NavKey {
        if active.isGrid { return playerFor(item) }
        if active.isSimpleApp || item.type == .movie || item.type == .series {
            return TitleDetails(itemId: item.id)
        }
        return playerFor(item)
    }

    /// Why `item` can't play in the time left.
    private func cantPlayNote(_ item: MediaItem) -> String {
        item.lengthLeft == nil
            ? "Length unknown: can't play on a timed account" : "Not enough time left for this one"
    }

    /// `item` in the player, from where it stopped.
    private func playerFor(_ item: MediaItem) -> TitlePlayer {
        let position = item.userData.resumePosition ?? .zero
        return TitlePlayer(
            itemId: item.id,
            startMs: position.components.seconds * 1000 + position.components.attoseconds
                / 1_000_000_000_000_000,
        )
    }
}
