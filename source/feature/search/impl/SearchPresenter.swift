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

/// What the presenter keeps between compositions.
private struct SearchStates {
    let phase: MutableState<SearchPhase>
    /// Being searched for now; one cut off by leaving the tab carries on when it's back.
    let request: MutableState<SearchRequest?>
    /// The last press of search taken, so coming back to the tab doesn't take it again.
    let lastPress: MutableState<Int>
    let words: MutableState<String>
    let modelStatus: MutableState<ModelStatus>
    /// Why OK on a card didn't play it.
    let notice: MutableState<String?>
    /// The player's been asked for and the tab hasn't been back since: another OK doesn't open a
    /// second one.
    let playerAsked: MutableState<Bool>
    /// The result cards as last made: a letter typed doesn't make them again.
    let made: SearchMadeResults
}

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
        let states = self.rememberStates(session: session, graph: graph)
        let watchTime = rememberWatchTime(
            library?.watchClock,
            session: session,
            navigator: navigator,
        )
        StartedEffect(0) { states.playerAsked.value = false }

        self.FollowsModel(states, session: session)
        if let graph {
            self.FollowsSearchField(graph.searchQuery, session: session, states: states)
        }
        self.SearchesWhenTypingPauses(session: session, states: states)
        if let library {
            self.FindsWhatIsAsked(library, session: session, states: states)
        }

        let eventSink = rememberEventSink { (event: SearchEvent) in
            self.handle(
                event,
                navigator: navigator,
                graph: graph,
                library: library,
                states: states,
                watchTime: watchTime,
            )
        }

        return Screen(self.stateOf(states, watchTime: watchTime), eventSink)
    }

    @Composable
    private func rememberStates(session: ObjectIdentifier?, graph: SessionGraph?) -> SearchStates {
        let phase = rememberRetained(key: session) { mutableStateOf(SearchPhase.nothing) }
        let request = rememberRetained(key: session) { mutableStateOf(SearchRequest?.none) }
        let lastPress = rememberRetained(key: session) { mutableStateOf(0) }
        let words = remember(session) { mutableStateOf(graph?.searchQuery.text.value ?? "") }
        let modelStatus = remember { mutableStateOf(languageModel.status) }
        let notice = remember(session) { mutableStateOf(String?.none) }
        let playerAsked = remember { mutableStateOf(false) }
        let made = remember(session) { SearchMadeResults() }
        return SearchStates(
            phase: phase,
            request: request,
            lastPress: lastPress,
            words: words,
            modelStatus: modelStatus,
            notice: notice,
            playerAsked: playerAsked,
            made: made,
        )
    }

    private func stateOf(_ states: SearchStates, watchTime: WatchTime) -> SearchState {
        let phase = states.phase.value
        return SearchState(
            query: states.words.value,
            working: workingText(phase),
            error: errorText(phase),
            results: resultsOf(phase, made: states.made),
            modelNote: modelNote(states.modelStatus.value),
            notice: states.notice.value,
            timeUp: watchTime.timeUp?.timeUpMessage,
            askModel: askLabel(states.words.value, phase: phase),
        )
    }

    /// The model's status; a spoken search that waited for the model goes through it once it's
    /// there.
    @Composable
    private func FollowsModel(_ states: SearchStates, session: ObjectIdentifier?) {
        StartedEffect(1) {
            for await status in languageModel.observeStatus() {
                guard !Task.isCancelled else { return }
                states.modelStatus.value = status
            }
        }
        let waiting =
            states.modelStatus.value == .downloaded && states.phase.value.askModelLater
        StartedEffect([AnyHashable(waiting), AnyHashable(session)]) {
            if waiting, let heard = states.phase.value.heard {
                states.request.value = .spoken(heard)
            }
        }
    }

    @Composable
    private func FindsWhatIsAsked(
        _ library: SessionLibrary,
        session: ObjectIdentifier?,
        states: SearchStates,
    ) {
        let findTitles = FindTitles(library: library.repository, model: languageModel)
        WhileSetEffect(states.request.value, key: session) { asked in
            await findTitles(asked) { next in states.phase.value = next }
            if !Task.isCancelled { states.request.value = nil }
        }
    }

    /// What's in the field, and each press of search.
    @Composable
    private func FollowsSearchField(
        _ query: SearchQuery,
        session: ObjectIdentifier?,
        states: SearchStates,
    ) {
        StartedEffect(session) {
            for await text in query.text.values {
                guard !Task.isCancelled else { return }
                states.words.value = text
            }
        }
        StartedEffect(session) {
            for await press in query.submitted.values {
                guard !Task.isCancelled else { return }
                guard let press, press.number != states.lastPress.value else { continue }
                states.lastPress.value = press.number
                self.take(press, states: states)
            }
        }
    }

    private func take(_ press: SearchSubmission, states: SearchStates) {
        if press.spoken {
            states.request.value = .spoken(press.text)
        } else if case .found(let found, _, _, _, _) = states.phase.value, found == press.text {
            // Already searched while typing: its results are on screen.
        } else if !press.text.allSatisfy(\.isWhitespace) {
            states.request.value = .pressed(press.text)
        }
    }

    /// A new letter starts the pause again. Spoken text goes through the model, not straight to the
    /// server.
    @Composable
    private func SearchesWhenTypingPauses(session: ObjectIdentifier?, states: SearchStates) {
        let typed = states.words.value
        StartedEffect([AnyHashable(typed), AnyHashable(session)]) {
            guard !typed.allSatisfy(\.isWhitespace) else { return }
            try? await Task.sleep(for: typingPause)
            guard !Task.isCancelled, typed != states.phase.value.heard else { return }
            if case .found(let found, _, _, _, _) = states.phase.value, found == typed { return }
            states.request.value = .typed(typed)
        }
    }

    private func handle(
        _ event: SearchEvent,
        navigator: any Navigator,
        graph: SessionGraph?,
        library: SessionLibrary?,
        states: SearchStates,
        watchTime: WatchTime,
    ) {
        switch event {
            case .itemClicked(let itemId):
                if let library {
                    openResult(itemId, in: library, navigator: navigator, states: states)
                }
            case .noticeClosed: states.notice.value = nil
            case .timeUpOk: watchTime.confirmTimeUp()
            case .queryChanged(let text, let submitted):
                states.words.value = text
                graph?.searchQuery.update(text, submitted: submitted)
            case .askModelClicked:
                let words = states.words.value
                if !words.allSatisfy(\.isWhitespace) {
                    graph?.searchQuery.update(words, submitted: true, spoken: true)
                }
        }
    }

    /// A movie or show opens its page; an episode (or another video) plays.
    private func openResult(
        _ itemId: String,
        in library: SessionLibrary,
        navigator: any Navigator,
        states: SearchStates,
    ) {
        guard case .found(_, _, _, let items, _) = states.phase.value,
            let media = items.first(where: { $0.id == itemId })
        else { return }
        if media.type == .movie || media.type == .series {
            navigator.push(TitleDetails(itemId: media.id))
        } else if !states.playerAsked.value {
            states.notice.value = refusalOf(media, clock: library.watchClock)
            if states.notice.value == nil {
                states.playerAsked.value = true
                navigator.push(TitlePlayer(itemId: media.id, startMs: startMsOf(media)))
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
