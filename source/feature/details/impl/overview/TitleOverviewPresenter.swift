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
        let itemId = arguments.itemId
        let graph = rememberSignedIn(signInManager)
        let session = graph.map { ObjectIdentifier($0) }
        let library = graph.map { libraryProviders.library(for: $0) }
        let kept = rememberRetained(key: session) { mutableStateOf(OverviewKept()) }
        let overviewOpen = rememberRetained { mutableStateOf(false) }
        let attempt = rememberRetained { mutableStateOf(0) }
        let rating = rememberAgeRating(
            catalogStore,
            baseUrl: graph?.active.baseUrl,
            itemId: itemId,
        )
        let time = rememberWatchTime(library?.watchClock, session: session, navigator: navigator)
        // The player's been asked for and this hasn't been back since: another OK doesn't open a
        // second one.
        let playerAsked = remember { mutableStateOf(false) }

        // Each time it's shown: coming back from the player, where it stopped changed.
        if let graph, let library {
            StartedEffect(
                OverviewLoad(
                    session: ObjectIdentifier(graph),
                    itemId: itemId,
                    attempt: attempt.value,
                )
            ) {
                playerAsked.value = false
                let loaded = await LoadOverview(library: library.repository)(itemId)
                guard !Task.isCancelled else { return }
                switch loaded {
                    case .error(let error): kept.value.error = error.message
                    case .content(let title): kept.value = OverviewKept(title: title)
                }
            }
        }

        let eventSink = rememberEventSink { (event: TitleOverviewEvent) in
            self.handle(
                event,
                navigator: navigator,
                library: library,
                kept: kept,
                overviewOpen: overviewOpen,
                attempt: attempt,
                playerAsked: playerAsked,
                time: time,
            )
        }

        let shown = kept.value.title
        var state = TitleOverviewState()
        if shown == nil && kept.value.error == nil {
            state.loadingMessage = phrases.message(
                .details,
                accent: graph?.active.kind == .plex ? .plex : .jellyfin,
            )
        }
        state.error = kept.value.error
        state.info = shown.map { itemInfoOf($0.item) }
        state.review = rating.review
        state.ownAge = rating.ownAge
        state.buttons = shown.map(buttonsOf) ?? []
        state.timeNote =
            kept.value.notice
            ?? time.minutesLeft.map {
                timeNoteOf(shown, minutesLeft: $0, clock: library?.watchClock)
            }
        state.overviewOpen = overviewOpen.value
        state.timeUp = time.timeUp
        return Screen(state, eventSink)
    }

    private func handle(
        _ event: TitleOverviewEvent,
        navigator: any Navigator,
        library: SessionLibrary?,
        kept: MutableState<OverviewKept>,
        overviewOpen: MutableState<Bool>,
        attempt: MutableState<Int>,
        playerAsked: MutableState<Bool>,
        time: WatchTime,
    ) {
        switch event {
            case .buttonClicked(let action):
                guard let library, let shown = kept.value.title else { return }
                switch action {
                    case .play, .restart:
                        play(
                            shown,
                            fromStart: action == .restart,
                            navigator: navigator,
                            library: library,
                            kept: kept,
                            playerAsked: playerAsked,
                            minutesLeft: time.minutesLeft,
                        )
                    case .favorite:
                        let favorite = !shown.item.userData.isFavorite
                        Task { @MainActor in
                            _ = await library.repository.setFavorite(
                                itemId: shown.item.id,
                                favorite: favorite,
                            )
                            kept.value.title?.item.userData.isFavorite = favorite
                        }
                    case .trailer, .watched, .mediaInfo: break  // not offered here
                }
            case .overviewShown(let open): overviewOpen.value = open
            case .timeUpOk: time.confirmTimeUp()
            case .retryClicked:
                if kept.value.error != nil {
                    kept.value.error = nil
                    attempt.value += 1
                }
            case .backClicked: navigator.back()
        }
    }

    /// From where it stopped, or the start (not once rewind is off); only what fits the time left.
    private func play(
        _ shown: OverviewTitle,
        fromStart: Bool,
        navigator: any Navigator,
        library: SessionLibrary,
        kept: MutableState<OverviewKept>,
        playerAsked: MutableState<Bool>,
        minutesLeft: Int?,
    ) {
        if playerAsked.value { return }
        let target = shown.toPlay
        let resume = target.userData.resumePosition
        let from = fromStart ? nil : resume
        let length = target.lengthFrom(from)
        if let rewindOff = rewindRefusal(
            library.watchClock.session,
            startMs: from?.milliseconds ?? 0,
            resume: resume,
        ) {
            kept.value.notice = rewindOff
        } else if library.watchClock.fits(length ?? .seconds(Int64(Int32.max))) {
            playerAsked.value = true
            kept.value.notice = nil
            Task { @MainActor in
                navigator.push(
                    await self.playerFor(target, from: from, library: library.repository)
                )
            }
        } else {
            kept.value.notice = doesntFitNote(length, minutesLeft: minutesLeft)
        }
    }

    /// The player for `target`, with the account's picks for it.
    private func playerFor(_ target: MediaItem, from: Duration?, library: any LibraryRepository)
        async -> TitlePlayer
    {
        let picks = ((try? await library.choice(itemId: target.id)) ?? nil)
            .picksFor(target.versions)
        return TitlePlayer(
            itemId: target.id,
            startMs: from?.milliseconds ?? 0,
            versionId: picks.versionId,
            audioId: picks.audioId,
            subtitleId: picks.subtitleId,
            fromDetails: true,
        )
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
