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

/// What the search screen says.
extension SearchPresenter {
    func errorText(_ phase: SearchPhase) -> String? {
        if case .failed(let message, _, _) = phase { message } else { nil }
    }

    func resultsOf(_ phase: SearchPhase, made: SearchMadeResults) -> SearchResults? {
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
    func workingText(_ phase: SearchPhase) -> String? {
        switch phase {
            case .thinking: "Working out what you meant…"
            case .searching(let words, _): "Searching for “\(words)”…"
            default: nil
        }
    }

    /// Offered for words in the field that haven't been asked about.
    func askLabel(_ words: String, phase: SearchPhase) -> String? {
        if !languageModel.canAnswer || words.allSatisfy(\.isWhitespace) || words == phase.heard {
            return nil
        }
        return "Ask AI what this is"
    }

    /// A line about the model when it's not simply ready: downloading, or failed.
    func modelNote(_ status: ModelStatus) -> String? {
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
