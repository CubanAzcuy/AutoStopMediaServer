import CoreAiApi
import SafeDI
import SdkApi

/// One of the models the app can ask, ranked: `RankedLanguageModels` asks the highest `priority`
/// that `canAnswer` first, and the next when it fails. A new one (the model on the box) goes into
/// the list in `RankedLanguageModels.init(geminiModel:)`.
public protocol RankedLanguageModel: LanguageModel {
    /// Higher is asked first.
    var priority: Int { get }
}

/// The app's `LanguageModel`: every `RankedLanguageModel` it has, best first. The first that
/// `canAnswer` answers; if it fails (offline, an error, no or a blank answer) the next one is
/// asked. The one that downloads (the model on the box) is what `status` follows and what the app
/// downloads. Where Kotlin gets the models as a set from Metro, they are listed here.
@Instantiable
public final class RankedLanguageModels: LanguageModel, Instantiable {
    @Received private let geminiModel: GeminiModel
    private let ranked: [any RankedLanguageModel]
    private let ready = StateHolder(ModelStatus.ready)

    public convenience init(geminiModel: GeminiModel) {
        self.init(geminiModel: geminiModel, models: [geminiModel])
    }

    /// For tests: these `models` instead of the app's.
    public init(geminiModel: GeminiModel, models: [any RankedLanguageModel]) {
        self.geminiModel = geminiModel
        ranked = models.sorted { $0.priority > $1.priority }
    }

    /// The one with a file to download; cloud models have nothing to fetch.
    private var downloading: (any RankedLanguageModel)? { ranked.first { $0.downloadBytes > 0 } }

    public var displayName: String { downloading?.displayName ?? ranked.first?.displayName ?? "" }
    public var downloadBytes: Int64 { ranked.reduce(0) { $0 + $1.downloadBytes } }
    public var status: ModelStatus { downloading?.status ?? ready.value }
    public var canAnswer: Bool { ranked.contains { $0.canAnswer } }

    public func observeStatus() -> AsyncStream<ModelStatus> {
        downloading?.observeStatus() ?? ready.values
    }

    public func startDownload() {
        for model in ranked { model.startDownload() }
    }

    public func answer(_ instruction: String, maxTokens: Int, temperature: Double) async -> String?
    {
        for model in ranked where model.canAnswer {
            // Each model turns its own failures into nil, and logs nothing of the request.
            if let answer = await model.answer(
                instruction,
                maxTokens: maxTokens,
                temperature: temperature,
            ),
                !answer.allSatisfy(\.isWhitespace)
            {
                return answer
            }
            if Task.isCancelled { return nil }
        }
        return nil
    }

    public func unload() async {
        for model in ranked { await model.unload() }
    }
}
