import CoreAiApi
import DataLibraryApi
import SdkApi

/// What to search for: typing (quietly), a press of search, or a description that was said.
public enum SearchRequest: Hashable, Sendable {
    case typed(String)
    case pressed(String)
    case spoken(String)
}

/// Where the search is. `heard`: the spoken description it's about, if it was one.
public enum SearchPhase: Equatable, Sendable {
    case nothing
    /// The model is working out which titles were meant.
    case thinking(heard: String)
    case searching(words: String, heard: String?)
    case failed(message: String, heard: String?, askModelLater: Bool)
    /// `items`, for `words` (nil: the best matches of several `guesses`).
    case found(
        words: String?,
        heard: String?,
        guesses: [TitleGuess],
        items: [MediaItem],
        askModelLater: Bool,
    )

    public var heard: String? {
        switch self {
            case .nothing: nil
            case .thinking(let heard): heard
            case .searching(_, let heard), .failed(_, let heard, _), .found(_, let heard, _, _, _):
                heard
        }
    }

    /// The spoken words were searched as they are; the model should be asked once it has arrived.
    public var askModelLater: Bool {
        switch self {
            case .failed(_, _, let later), .found(_, _, _, _, let later): later
            default: false
        }
    }
}

/// Longest model answer: `maxGuesses` lines of title and year.
private let guessTokens = 90

/// Runs one `SearchRequest`, telling each `SearchPhase` on the way. What was said is a description,
/// not a title: the `model` names its likeliest titles first, and the server is searched for each.
/// Without a model to ask (no key, or the box's not downloaded yet), the words are searched as they
/// are.
public struct FindTitles: Sendable {
    private let library: any LibraryRepository
    private let model: any LanguageModel

    public init(library: any LibraryRepository, model: any LanguageModel) {
        self.library = library
        self.model = model
    }

    /// `emit` gets each phase, until the task is cancelled.
    @MainActor
    public func callAsFunction(_ request: SearchRequest, emit: (SearchPhase) -> Void) async {
        switch request {
            // Quietly: what's on screen stays until the new results come.
            case .typed(let text):
                let found = await search(text)
                if !Task.isCancelled { emit(found) }
            case .pressed(let text):
                emit(.searching(words: text, heard: nil))
                let found = await search(text)
                if !Task.isCancelled { emit(found) }
            case .spoken(let description):
                await searchDescription(description, emit: emit)
        }
    }

    @MainActor
    private func searchDescription(_ description: String, emit: (SearchPhase) -> Void) async {
        emit(.thinking(heard: description))
        let answer = await model.answer(titlePrompt(description), maxTokens: guessTokens)
        if Task.isCancelled { return }
        let guesses = answer.map(parseTitleGuesses) ?? []
        // No model could answer (offline before the box's model is downloaded): get it, and ask
        // again then.
        let later = answer == nil && isDownloadable(model.status)
        if later { model.startDownload() }
        if let first = guesses.first {
            emit(.searching(words: first.title, heard: description))
            let matches = await bestMatches(guesses)
            if Task.isCancelled { return }
            if !matches.isEmpty {
                emit(
                    .found(
                        words: nil,
                        heard: description,
                        guesses: guesses,
                        items: matches,
                        askModelLater: false,
                    )
                )
                return
            }
        }
        // No titles named, or none of them found: the description as it was said.
        emit(.searching(words: description, heard: description))
        let found = await search(
            description,
            heard: description,
            guesses: guesses,
            askModelLater: later,
        )
        if !Task.isCancelled { emit(found) }
    }

    private func isDownloadable(_ status: ModelStatus) -> Bool {
        switch status {
            case .notDownloaded, .downloading: true
            default: false
        }
    }

    /// Searches every guess at once and merges what they find, in the guesses' order (the model's
    /// likeliest first), each title once; a guess's own year comes first among its results.
    private func bestMatches(_ guesses: [TitleGuess]) async -> [MediaItem] {
        let answers = await withTaskGroup(of: (Int, [MediaItem]).self) { group in
            for (order, guess) in guesses.enumerated() {
                group.addTask {
                    guard case .content(let items) = await library.search(query: guess.title) else {
                        return (order, [])
                    }
                    let ofItsYear = items.filter { guess.year != nil && $0.year == guess.year }
                    return (
                        order,
                        ofItsYear + items.filter { !(guess.year != nil && $0.year == guess.year) },
                    )
                }
            }
            var found = [[MediaItem]](repeating: [], count: guesses.count)
            for await (order, items) in group { found[order] = items }
            return found
        }
        var seen = Set<String>()
        return answers.flatMap { $0 }.filter { seen.insert($0.id).inserted }
    }

    private func search(
        _ words: String,
        heard: String? = nil,
        guesses: [TitleGuess] = [],
        askModelLater: Bool = false,
    ) async -> SearchPhase {
        switch await library.search(query: words) {
            case .content(let items):
                .found(
                    words: words,
                    heard: heard,
                    guesses: guesses,
                    items: items,
                    askModelLater: askModelLater,
                )
            case .error(let error):
                .failed(message: error.message, heard: heard, askModelLater: askModelLater)
        }
    }
}
