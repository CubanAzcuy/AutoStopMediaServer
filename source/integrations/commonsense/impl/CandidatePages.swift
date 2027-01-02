import CoreAiApi
import CoreStorageApi
import IntegrationsCommonSenseApi
import _StringProcessing

/// How long the model gets per title (the on-device fallback is far slower: it's skipped).
private let answerTime: Duration = .seconds(20)
private let suggestions = 3
private let answerTokens = 160

/// Review pages that might be a title's, for when Common Sense's search missed it: the language
/// model's suggestions (it knows US titles: Arrietty is "the-secret-world-of-arrietty", Star Wars
/// is "star-wars-episode-iv-a-new-hope"), then guesses from the title (the plain slug, and the "-0"
/// / "-1" Common Sense gives a second film of the same name). They're only candidates: each is read
/// and kept only if its year and kind fit (see `fits`).
struct CandidatePages {
    let model: any LanguageModel

    /// `item`'s candidate pages, best first, no repeats.
    func forItem(_ item: CatalogItem) async -> [String] {
        var seen = Set<String>()
        return (await suggested(item) + guessed(item)).filter { seen.insert($0).inserted }
    }

    private func suggested(_ item: CatalogItem) async -> [String] {
        let kind = item.kind == .show ? "TV show" : "movie"
        let year = item.year.map { " (\($0))" } ?? ""
        let instruction =
            """
            Give the Common Sense Media review page URLs for the \(kind) \
            \"\(item.title)\"\(year).\u{20}
            """
                + """
                It may be listed under its US title. Reply with only up to \(suggestions) URLs on \
                commonsensemedia.org, best first, one per line.
                """
        let answer = await withTaskGroup(of: String?.self) { race in
            race.addTask { await model.answer(instruction, maxTokens: answerTokens) }
            race.addTask {
                try? await Task.sleep(for: answerTime)
                return nil
            }
            let first = await race.next().flatMap { $0 }
            race.cancelAll()
            return first
        }
        let reviewUrl = #/https://www\.commonsensemedia\.org/(?:movie|tv)-reviews/[a-z0-9-]+/#
        var seen = Set<String>()
        let urls = (answer ?? "").matches(of: reviewUrl).map { String($0.output) }
            .filter { seen.insert($0).inserted }
        return Array(urls.prefix(suggestions))
    }

    private func guessed(_ item: CatalogItem) -> [String] {
        let base = commonSenseReviewUrl(item.title, show: item.kind == .show)
        return [base, "\(base)-0", "\(base)-1"]
    }
}
