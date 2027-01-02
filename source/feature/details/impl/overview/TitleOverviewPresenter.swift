import CoreNavigation
import CorePresenter
import CoreStorageApi
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// An age-limited sub account's overview of a title: what it is, its age, and play. A show plays
/// the next episode to watch (the one part-way through, else the first not watched). Everything
/// comes through the account's library (its age limit, its own watching and favourites).
@Instantiable
public struct TitleOverviewPresenter: Presenter, Instantiable {
    @Forwarded private let arguments: DetailsArguments
    @Received private let signInManager: any SignInManager
    @Received private let libraryProviders: any LibraryProviders
    @Received private let catalogStore: any CatalogStore
    private let phrases: any LoadingPhrases

    public init(
        arguments: DetailsArguments,
        signInManager: any SignInManager,
        libraryProviders: any LibraryProviders,
        catalogStore: any CatalogStore,
        phrases: any LoadingPhrases = DefaultLoadingPhrases(),
    ) {
        self.arguments = arguments
        self.signInManager = signInManager
        self.libraryProviders = libraryProviders
        self.catalogStore = catalogStore
        self.phrases = phrases
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<TitleOverviewState, TitleOverviewEvent>
    {
        let graph = rememberSignedIn(signInManager)
        let session = graph.map { ObjectIdentifier($0) }
        let library = graph.map { libraryProviders.library(for: $0) }
        let memory = self.rememberMemory(session: session)
        let rating = rememberAgeRating(
            catalogStore,
            baseUrl: graph?.active.baseUrl,
            itemId: arguments.itemId,
        )
        let time = rememberWatchTime(library?.watchClock, session: session, navigator: navigator)
        if let graph, let library {
            self.LoadsOverview(graph: graph, library: library.repository, memory: memory)
        }

        let eventSink = rememberEventSink { (event: TitleOverviewEvent) in
            OverviewEvents(navigator: navigator, library: library, memory: memory, time: time)
                .handle(event)
        }

        var state = self.stateOf(memory.kept.value, graph: graph, rating: rating)
        state.timeNote =
            memory.kept.value.notice
            ?? time.minutesLeft.map {
                timeNoteOf(memory.kept.value.title, minutesLeft: $0, clock: library?.watchClock)
            }
        state.overviewOpen = memory.overviewOpen.value
        state.timeUp = time.timeUp
        return Screen(state, eventSink)
    }

    @Composable
    private func rememberMemory(session: ObjectIdentifier?) -> OverviewMemory {
        let kept = rememberRetained(key: session) { mutableStateOf(OverviewKept()) }
        let overviewOpen = rememberRetained { mutableStateOf(false) }
        let attempt = rememberRetained { mutableStateOf(0) }
        let playerAsked = remember { mutableStateOf(false) }
        return OverviewMemory(
            kept: kept,
            overviewOpen: overviewOpen,
            attempt: attempt,
            playerAsked: playerAsked,
        )
    }

    /// Each time it's shown: coming back from the player, where it stopped changed.
    @Composable
    private func LoadsOverview(
        graph: SessionGraph,
        library: any LibraryRepository,
        memory: OverviewMemory,
    ) {
        let itemId = arguments.itemId
        StartedEffect(
            OverviewLoad(
                session: ObjectIdentifier(graph),
                itemId: itemId,
                attempt: memory.attempt.value,
            )
        ) {
            memory.playerAsked.value = false
            let loaded = await LoadOverview(library: library)(itemId)
            guard !Task.isCancelled else { return }
            switch loaded {
                case .error(let error): memory.kept.value.error = error.message
                case .content(let title): memory.kept.value = OverviewKept(title: title)
            }
        }
    }

    /// The title and its age; what depends on the time left is added after.
    private func stateOf(_ kept: OverviewKept, graph: SessionGraph?, rating: AgeRating)
        -> TitleOverviewState
    {
        let shown = kept.title
        var state = TitleOverviewState()
        if shown == nil && kept.error == nil {
            state.loadingMessage = phrases.message(
                .details,
                accent: graph?.active.kind == .plex ? .plex : .jellyfin,
            )
        }
        state.error = kept.error
        state.info = shown.map { itemInfoOf($0.item) }
        state.review = rating.review
        state.ownAge = rating.ownAge
        state.buttons = shown.map(buttonsOf) ?? []
        return state
    }

    /// Play (or Resume, or a show's next episode), Restart when part-way, and Favourite.
    private func buttonsOf(_ title: OverviewTitle) -> [DetailsButton] {
        let resume = title.toPlay.userData.resumePosition
        let playLabel = title.nextEpisode.flatMap(label).map { "Play \($0)" } ?? "Play"
        var buttons: [DetailsButton] = []
        if let resume {
            buttons.append(DetailsButton(.play, "Resume from \(clock(resume))"))
        } else if title.item.type != .series || title.nextEpisode != nil {
            buttons.append(DetailsButton(.play, playLabel))
        }
        if resume != nil { buttons.append(DetailsButton(.restart, "Start over")) }
        buttons.append(favoriteButton(title.item))
        return buttons
    }

    /// A timed account's line under the buttons: the time left, or why Play won't play.
    private func timeNoteOf(_ shown: OverviewTitle?, minutesLeft: Int, clock: (any WatchClock)?)
        -> String
    {
        // A show with no episode to play has nothing to measure.
        guard let target = shown?.toPlay, target.type != .series else {
            return "\(minutesLeft) min left"
        }
        if let length = target.lengthFrom(target.userData.resumePosition),
            clock?.fits(length) == true
        {
            return "\(minutesLeft) min left"
        }
        return doesntFitNote(
            target.lengthFrom(target.userData.resumePosition),
            minutesLeft: minutesLeft,
        )
    }

    /// "S1 · E3"; nil when the server didn't number it.
    private func label(_ episode: MediaItem) -> String? {
        guard let season = episode.seasonNumber else {
            return episode.episodeNumber.map { "E\($0)" }
        }
        guard let number = episode.episodeNumber else { return nil }
        return "S\(season) · E\(number)"
    }
}
