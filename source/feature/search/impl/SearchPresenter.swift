import CoreAiApi
import CoreNavigation
import CorePresenter
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime

/// How long typing has to pause before it searches.
private let typingPause: Duration = .milliseconds(400)

/// Searches the server as the user types (after a short pause), or when they press search. What
/// they say (or ask) is a description, not a title: the `LanguageModel` (Gemini) names its
/// likeliest titles first, and the server is searched for each. Without a model to ask (no key in
/// this build), the words are searched as they are.
@Instantiable
public struct SearchPresenter: Presenter, Instantiable {
    @Received private let signInManager: any SignInManager
    @Received private let libraryProviders: any LibraryProviders
    @Received private let languageModel: any LanguageModel

    public init(
        signInManager: any SignInManager,
        libraryProviders: any LibraryProviders,
        languageModel: any LanguageModel,
    ) {
        self.signInManager = signInManager
        self.libraryProviders = libraryProviders
        self.languageModel = languageModel
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<SearchState, SearchEvent> {
        let graph = rememberSignedIn(signInManager)
        let session = graph.map { ObjectIdentifier($0) }
        let library = graph.map { libraryProviders.library(for: $0) }
        let phase = rememberRetained(key: session) { mutableStateOf(SearchPhase.nothing) }
        // Being searched for now; one cut off by leaving the tab carries on when it's back.
        let request = rememberRetained(key: session) { mutableStateOf(SearchRequest?.none) }
        // The last press of search taken, so coming back to the tab doesn't take it again.
        let lastPress = rememberRetained(key: session) { mutableStateOf(0) }
        let words = remember(session) { mutableStateOf(graph?.searchQuery.text.value ?? "") }
        let modelStatus = remember { mutableStateOf(languageModel.status) }
        let watchTime = rememberWatchTime(
            library?.watchClock,
            session: session,
            navigator: navigator,
        )
        // Why OK on a card didn't play it.
        let notice = remember(session) { mutableStateOf(String?.none) }
        // The player's been asked for and the tab hasn't been back since: another OK doesn't open a
        // second one.
        let playerAsked = remember { mutableStateOf(false) }
        // The result cards as last made: a letter typed doesn't make them again.
        let made = remember(session) { SearchMadeResults() }
        StartedEffect(0) { playerAsked.value = false }

        StartedEffect(1) {
            for await status in languageModel.observeStatus() {
                guard !Task.isCancelled else { return }
                modelStatus.value = status
            }
        }
        if let graph {
            self.FollowsSearchField(
                graph.searchQuery,
                session: session,
                words: words,
                lastPress: lastPress,
                request: request,
                phase: phase,
            )
        }
        self.SearchesWhenTypingPauses(
            words.value,
            session: session,
            phase: phase,
            request: request,
        )
        if let library {
            let findTitles = FindTitles(library: library.repository, model: languageModel)
            WhileSetEffect(request.value, key: session) { asked in
                await findTitles(asked) { next in phase.value = next }
                if !Task.isCancelled { request.value = nil }
            }
        }
        // The model just arrived: the spoken search that waited for it goes through it now.
        let waiting = modelStatus.value == .downloaded && phase.value.askModelLater
        StartedEffect([AnyHashable(waiting), AnyHashable(session)]) {
            if waiting, let heard = phase.value.heard { request.value = .spoken(heard) }
        }

        let eventSink = rememberEventSink { (event: SearchEvent) in
            self.handle(
                event,
                navigator: navigator,
                graph: graph,
                library: library,
                phase: phase.value,
                words: words,
                notice: notice,
                playerAsked: playerAsked,
                watchTime: watchTime,
            )
        }

        return Screen(
            SearchState(
                query: words.value,
                working: workingText(phase.value),
                error: errorText(phase.value),
                results: resultsOf(phase.value, made: made),
                modelNote: modelNote(modelStatus.value),
                notice: notice.value,
                timeUp: watchTime.timeUp?.timeUpMessage,
                askModel: askLabel(words.value, phase: phase.value),
            ),
            eventSink,
        )
    }

    /// What's in the field, and each press of search.
    @Composable
    private func FollowsSearchField(
        _ query: SearchQuery,
        session: ObjectIdentifier?,
        words: MutableState<String>,
        lastPress: MutableState<Int>,
        request: MutableState<SearchRequest?>,
        phase: MutableState<SearchPhase>,
    ) {
        StartedEffect(session) {
            for await text in query.text.values {
                guard !Task.isCancelled else { return }
                words.value = text
            }
        }
        StartedEffect(session) {
            for await press in query.submitted.values {
                guard !Task.isCancelled else { return }
                guard let press, press.number != lastPress.value else { continue }
                lastPress.value = press.number
                if press.spoken {
                    request.value = .spoken(press.text)
                } else if case .found(let found, _, _, _, _) = phase.value, found == press.text {
                    // Already searched while typing: its results are on screen.
                } else if !press.text.allSatisfy(\.isWhitespace) {
                    request.value = .pressed(press.text)
                }
            }
        }
    }

    /// A new letter starts the pause again. Spoken text goes through the model, not straight to the
    /// server.
    @Composable
    private func SearchesWhenTypingPauses(
        _ typed: String,
        session: ObjectIdentifier?,
        phase: MutableState<SearchPhase>,
        request: MutableState<SearchRequest?>,
    ) {
        StartedEffect([AnyHashable(typed), AnyHashable(session)]) {
            guard !typed.allSatisfy(\.isWhitespace) else { return }
            try? await Task.sleep(for: typingPause)
            guard !Task.isCancelled, typed != phase.value.heard else { return }
            if case .found(let found, _, _, _, _) = phase.value, found == typed { return }
            request.value = .typed(typed)
        }
    }

    private func handle(
        _ event: SearchEvent,
        navigator: any Navigator,
        graph: SessionGraph?,
        library: SessionLibrary?,
        phase: SearchPhase,
        words: MutableState<String>,
        notice: MutableState<String?>,
        playerAsked: MutableState<Bool>,
        watchTime: WatchTime,
    ) {
        switch event {
            case .itemClicked(let itemId):
                guard let library, case .found(_, _, _, let items, _) = phase,
                    let media = items.first(where: { $0.id == itemId })
                else { return }
                // A movie or show opens its page; an episode (or another video) plays.
                if media.type == .movie || media.type == .series {
                    navigator.push(TitleDetails(itemId: media.id))
                } else if !playerAsked.value {
                    notice.value = refusalOf(media, clock: library.watchClock)
                    if notice.value == nil {
                        playerAsked.value = true
                        navigator.push(TitlePlayer(itemId: media.id, startMs: startMsOf(media)))
                    }
                }
            case .noticeClosed: notice.value = nil
            case .timeUpOk: watchTime.confirmTimeUp()
            case .queryChanged(let text, let submitted):
                words.value = text
                graph?.searchQuery.update(text, submitted: submitted)
            case .askModelClicked:
                if !words.value.allSatisfy(\.isWhitespace) {
                    graph?.searchQuery.update(words.value, submitted: true, spoken: true)
                }
        }
    }

    private func errorText(_ phase: SearchPhase) -> String? {
        if case .failed(let message, _, _) = phase { message } else { nil }
    }

    private func resultsOf(_ phase: SearchPhase, made: SearchMadeResults) -> SearchResults? {
        guard case .found(let words, let heard, let guesses, let items, _) = phase else {
            return nil
        }
        if made.items != items {
            var seen = Set<String>()
            made.items = items
            made.cards = items.filter { seen.insert($0.id).inserted }.map(shelfCardOf)
        }
        return SearchResults(
            heading: words.map { "Results for \($0)" } ?? "Best matches",
            heard: heard.map { "You asked: “\($0)”" },
            guesses: guesses.isEmpty
                ? nil : "Looked for: " + guesses.map(\.description).joined(separator: " · "),
            nothingFound: "Nothing found for \(heard ?? words ?? "")",
            cards: made.cards,
        )
    }

    /// What the working view says: thinking about what was asked, or searching for a title.
    private func workingText(_ phase: SearchPhase) -> String? {
        switch phase {
            case .thinking: "Working out what you meant…"
            case .searching(let words, _): "Searching for “\(words)”…"
            default: nil
        }
    }

    /// Offered for words in the field that haven't been asked about.
    private func askLabel(_ words: String, phase: SearchPhase) -> String? {
        if !languageModel.canAnswer || words.allSatisfy(\.isWhitespace) || words == phase.heard {
            return nil
        }
        return "Ask AI what this is"
    }

    /// A line about the model when it's not simply ready: downloading, or failed.
    private func modelNote(_ status: ModelStatus) -> String? {
        switch status {
            case .downloading(let fraction):
                """
                Getting \(languageModel.displayName) ready for spoken searches: \
                \(Int((fraction * 100).rounded()))%
                """
            case .failed(let reason): "Spoken searches use your words as they are (\(reason))"
            default: nil
        }
    }
}
