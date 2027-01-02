// What the app asks a language model, whichever model it is.

/// Where the model is. A cloud model (`GeminiModel`) is always `ready`.
public enum ModelStatus: Equatable, Sendable {
    /// Not on the box yet: `LanguageModel.startDownload` it first.
    case notDownloaded
    /// Downloading: `fraction` done, 0–1.
    case downloading(fraction: Double)
    /// On the box; it loads on the first answer.
    case downloaded
    /// Loaded and answering.
    case ready
    case failed(reason: String)
}

/// A language model that answers one instruction at a time (no chat history). The app's is
/// `RankedLanguageModels`: `GeminiModel` in the cloud first, then (not ported yet) Gemma on the box
/// when it can't.
///
///     model.startDownload()   // no-op for the cloud model, or once it's on the box let titles =
///                             await model.answer("Name the movie about a hacker who learns reality
///                             is a simulation.")
public protocol LanguageModel: Sendable {
    /// Its name, for the screen ("Gemini 3.5 Flash-Lite", "Gemma 3 1B").
    var displayName: String { get }

    /// How much it downloads before it can answer (0 for a cloud model).
    var downloadBytes: Int64 { get }

    var status: ModelStatus { get }

    /// The current status, then each new one.
    func observeStatus() -> AsyncStream<ModelStatus>

    /// Whether it can answer now at all (it has its API key, or its file is on the box): false, and
    /// the screens don't offer it.
    var canAnswer: Bool { get }

    /// Starts downloading it if it isn't on the box and isn't already downloading; `status` shows
    /// the progress. It runs in the model's own task, so it carries on when the screen that started
    /// it closes. Nothing to do for a cloud model.
    func startDownload()

    /// The model's answer to `instruction` (one user turn), at most `maxTokens` long. `temperature`
    /// 0 always picks the likeliest words (steadiest for facts). Nil when it can't answer (no key,
    /// not downloaded, offline, a failed request).
    func answer(_ instruction: String, maxTokens: Int, temperature: Double) async -> String?

    /// Frees a loaded model's memory (it loads again on the next answer).
    func unload() async
}

extension LanguageModel {
    public func answer(_ instruction: String, maxTokens: Int = 64) async -> String? {
        await answer(instruction, maxTokens: maxTokens, temperature: 0)
    }
}
