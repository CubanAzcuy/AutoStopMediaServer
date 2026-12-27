import CoreNavigation
import CorePresenter
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// What the last load came to.
private enum Collection: Equatable {
    case loaded(cards: [ShelfCard], letters: LetterIndex)
    case failed(String)
}

/// One showing's load: of whose session, and the how-many-th try.
private struct Load: Hashable {
    var session: ObjectIdentifier
    var attempt: Int
}

/// Loads every movie, or every show (`type`): the server's whole collection, A–Z. Kotlin's `MoviesPresenter` and `ShowsPresenter`.
@Instantiable
public struct LibraryPresenter: Presenter, Instantiable {
    @Forwarded private let type: LibraryType
    @Received private let signInManager: any SignInManager
    @Received private let libraryProviders: any LibraryProviders
    private let phrases: any LoadingPhrases

    public init(type: LibraryType, signInManager: any SignInManager, libraryProviders: any LibraryProviders,
                phrases: any LoadingPhrases = DefaultLoadingPhrases()) {
        self.type = type
        self.signInManager = signInManager
        self.libraryProviders = libraryProviders
        self.phrases = phrases
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<LibraryState, LibraryEvent> {
        let graph = rememberSignedIn(signInManager)
        let session = graph.map { ObjectIdentifier($0) }
        let collection = rememberRetained(key: session) { mutableStateOf(Collection?.none) }
        // What had been played when the list on screen was loaded.
        let playedAtLoad = rememberRetained(key: session) { mutableStateOf(Set<String>()) }
        let attempt = rememberRetained { mutableStateOf(0) }

        // Coming back to this tab keeps what it loaded, unless it failed (tried again) or something has been played since (loaded again behind
        // the list, for the watched marks). A 401 has already ended the session by the time this sees it.
        if let graph {
            let repository = libraryProviders.library(for: graph).repository
            StartedEffect(Load(session: ObjectIdentifier(graph), attempt: attempt.value)) {
                await load(repository, collection: collection, playedAtLoad: playedAtLoad)
            }
        }

        let eventSink = rememberEventSink { (event: LibraryEvent) in
            switch event {
            case .itemClicked(let itemId): navigator.push(TitleDetails(itemId: itemId))
            case .retryClicked: if case .failed = collection.value { attempt.value += 1 }
            }
        }

        let stage: LibraryStage = switch collection.value {
        case .loaded(let cards, let letters): .loaded(cards: cards, letters: letters)
        case .failed(let reason): .failed(reason)
        case nil: .loading(phrases.message(type == .movies ? .movies : .shows, accent: graph?.active.kind == .plex ? .plex : .jellyfin))
        }
        return Screen(LibraryState(stage: stage), eventSink)
    }

    @MainActor
    private func load(_ repository: any LibraryRepository, collection: MutableState<Collection?>,
                      playedAtLoad: MutableState<Set<String>>) async {
        let played = repository.playedThisSignIn
        if case .loaded = collection.value, played == playedAtLoad.value { return }
        // After a failure, the loading board again.
        if case .failed = collection.value { collection.value = nil }
        let answer = await repository.fetchAll(type: type)
        guard !Task.isCancelled else { return }
        switch answer {
        case .content(let items):
            var seen = Set<String>()
            let once = items.filter { seen.insert($0.id).inserted }
            collection.value = .loaded(cards: once.map(shelfCardOf), letters: letterIndexOf(once.map(\.sortName)))
            playedAtLoad.value = played
        // A failure never replaces a list already on screen.
        case .error(let error):
            if case .loaded = collection.value { return }
            collection.value = .failed(error.message)
        }
    }
}
