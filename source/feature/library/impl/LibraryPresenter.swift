import CoreNavigation
import CorePresenter
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// Loads every movie, or every show (`type`): the server's whole collection, A–Z. Kotlin's
/// `MoviesPresenter` and `ShowsPresenter`.
@Instantiable
public struct LibraryPresenter: Presenter, Instantiable {
    @Forwarded private let type: LibraryType
    @Received private let signInManager: any SignInManager
    @Received private let libraryProviders: any LibraryProviders
    private let phrases: any LoadingPhrases
    /// Time since some fixed moment, for the pause that starts type-ahead over.
    private let uptime: @Sendable () -> Duration

    public init(
        type: LibraryType,
        signInManager: any SignInManager,
        libraryProviders: any LibraryProviders,
        phrases: any LoadingPhrases = DefaultLoadingPhrases(),
        uptime: @escaping @Sendable () -> Duration = sinceStart,
    ) {
        self.uptime = uptime
        self.type = type
        self.signInManager = signInManager
        self.libraryProviders = libraryProviders
        self.phrases = phrases
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<LibraryState, LibraryEvent> {
        let graph = rememberSignedIn(signInManager)
        let session = graph.map { ObjectIdentifier($0) }
        let collection = rememberRetained(key: session) { mutableStateOf(LibraryCollection?.none) }
        // What had been played when the list on screen was loaded.
        let playedAtLoad = rememberRetained(key: session) { mutableStateOf(Set<String>()) }
        let attempt = rememberRetained { mutableStateOf(0) }
        let find = rememberRetained(key: session) { mutableStateOf("") }
        let typing = remember(session) { mutableStateOf(TypeAhead()) }
        let jump = remember(session) { mutableStateOf(LibraryJump?.none) }
        // The list as shown, worked out again only for another list or other words.
        let shown = remember([AnyHashable(loadNumber(collection.value)), AnyHashable(find.value)]) {
            shownOf(collection.value, find: find.value)
        }

        // Coming back to this tab keeps what it loaded, unless it failed (tried again) or something
        // has been played since (loaded again behind the list, for the watched marks). A 401 has
        // already ended the session by the time this sees it.
        if let graph {
            let repository = libraryProviders.library(for: graph).repository
            StartedEffect(LibraryLoad(session: ObjectIdentifier(graph), attempt: attempt.value)) {
                await load(repository, collection: collection, playedAtLoad: playedAtLoad)
            }
        }

        let eventSink = rememberEventSink { (event: LibraryEvent) in
            switch event {
                case .itemClicked(let itemId): navigator.push(TitleDetails(itemId: itemId))
                case .retryClicked: if case .failed = collection.value { attempt.value += 1 }
                case .findChanged(let text): find.value = text
                case .typed(let character):
                    self.type(character, shown: shown, typing: typing, jump: jump)
            }
        }

        let stage: LibraryStage =
            switch collection.value {
                case .loaded: .loaded(cards: shown.cards, letters: shown.letters)
                case .failed(let reason): .failed(reason)
                case nil:
                    .loading(
                        phrases.message(
                            type == .movies ? .movies : .shows,
                            accent: graph?.active.kind == .plex ? .plex : .jellyfin,
                        )
                    )
            }
        return Screen(LibraryState(stage: stage, find: find.value, jump: jump.value), eventSink)
    }

    /// Type-ahead: jumps to the title that starts with what has been typed.
    private func type(
        _ character: Character,
        shown: LibraryShown,
        typing: MutableState<TypeAhead>,
        jump: MutableState<LibraryJump?>,
    ) {
        typing.value = typing.value.adding(character, at: uptime())
        guard
            let index = typeAheadIndex(
                typing.value.typed,
                titles: shown.cards.map(\.title),
                sortNames: shown.sortNames,
            )
        else { return }
        jump.value = LibraryJump(index: index, number: (jump.value?.number ?? 0) + 1)
    }

    @MainActor
    private func load(
        _ repository: any LibraryRepository,
        collection: MutableState<LibraryCollection?>,
        playedAtLoad: MutableState<Set<String>>,
    ) async {
        let played = repository.playedThisSignIn
        if case .loaded = collection.value, played == playedAtLoad.value { return }
        // After a failure, the loading board again.
        if case .failed = collection.value { collection.value = nil }
        let answer = await repository.fetchAll(type: type)
        guard !Task.isCancelled else { return }
        switch answer {
            case .content(let items):
                // A whole library's cards: not on the main thread.
                let made = await Task.detached { LibraryCards(items) }.value
                guard !Task.isCancelled else { return }
                collection.value = .loaded(
                    cards: made.cards,
                    sortNames: made.sortNames,
                    letters: made.letters,
                    number: loadNumber(collection.value) + 1,
                )
                playedAtLoad.value = played
            // A failure never replaces a list already on screen.
            case .error(let error):
                if case .loaded = collection.value { return }
                collection.value = .failed(error.message)
        }
    }

    private func loadNumber(_ collection: LibraryCollection?) -> Int {
        if case .loaded(_, _, _, let number) = collection { number } else { 0 }
    }

    /// All of the list, or what of it matches `find`, best first.
    private func shownOf(_ collection: LibraryCollection?, find: String) -> LibraryShown {
        guard case .loaded(let cards, let sortNames, let letters, _) = collection else {
            return LibraryShown()
        }
        if find.allSatisfy(\.isWhitespace) {
            return LibraryShown(cards: cards, sortNames: sortNames, letters: letters)
        }
        let matches = titlesMatching(find, titles: cards.map(\.title), sortNames: sortNames)
        return LibraryShown(
            cards: matches.map { cards[$0] },
            sortNames: matches.map { sortNames[$0] },
            letters: [:],
        )
    }
}

private let started = ContinuousClock.now

/// Time since the first ask.
@Sendable
public func sinceStart() -> Duration { ContinuousClock.now - started }
