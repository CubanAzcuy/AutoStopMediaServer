import CoreAiApi
import SafeDI
import SdkApi
import SwiftMultiplatformHttp

/// Google's Gemini 3.5 Flash-Lite in the cloud (`GeminiApi`): fast (about a second) and knows its
/// films, where a model small enough for a TV box doesn't. Ranked first (`priority`); it can answer
/// when this build has an API key (local.properties `gemini.apiKey`, or `GEMINI_API_KEY` while
/// building). Only the instruction is sent.
@Instantiable
public struct GeminiModel: RankedLanguageModel, Instantiable {
    @Received private let http: any HttpClient
    private let apiKey: String
    private let endpoint: String

    /// The key is the one built into the app (`builtGeminiKey`, written while building; empty
    /// without one).
    public init(http: any HttpClient) {
        self.init(http: http, apiKey: builtGeminiKey, endpoint: geminiEndpoint)
    }

    public init(http: any HttpClient, apiKey: String, endpoint: String = geminiEndpoint) {
        self.http = http
        self.apiKey = apiKey
        self.endpoint = endpoint
    }

    public var priority: Int { 100 }
    public var canAnswer: Bool { !apiKey.allSatisfy(\.isWhitespace) }
    public var displayName: String { "Gemini 3.5 Flash-Lite" }
    public var downloadBytes: Int64 { 0 }
    public var status: ModelStatus { .ready }

    public func observeStatus() -> AsyncStream<ModelStatus> {
        AsyncStream { continuation in
            continuation.yield(.ready)
            continuation.finish()
        }
    }

    public func startDownload() {}

    public func unload() async {}

    public func answer(_ instruction: String, maxTokens: Int, temperature: Double) async -> String?
    {
        guard canAnswer else { return nil }
        let api = GeminiApi(apiKey: apiKey, endpoint: endpoint, http: http)
        do {
            return try await api.generate(
                instruction,
                temperature: temperature,
                maxTokens: maxTokens,
            )
        } catch {
            // Never the request in the log: it carries the key and what was asked.
            return nil
        }
    }
}
