import CoreBasics
import SwiftMultiplatformHttp

/// The model's generateContent address. A screen check points it at a made-up server; never
/// committed that way.
public let geminiEndpoint =
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent"

/// A short answer comes in about a second; the first call of the day can take ten.
private let requestTimeoutSeconds: Double = 20

/// Gemini answered with an error status.
struct GeminiFailure: Error {
    var status: Int
}

/// The Gemini API's generateContent call, typed: one instruction in, the text of the first answer
/// out, on the app's HTTP client (`http`). `apiKey` goes in a header, never the URL, and isn't sent
/// on to another address (redirects aren't followed).
struct GeminiApi {
    let apiKey: String
    let endpoint: String
    let http: any HttpClient

    /// The answer's text; nil when Gemini gave none. Throws on a failed call (an error status, no
    /// network).
    func generate(_ instruction: String, temperature: Double, maxTokens: Int) async throws
        -> String?
    {
        let body = GeminiRequest(
            contents: [GeminiRequest.Content(parts: [GeminiRequest.Part(text: instruction)])],
            generationConfig: GeminiRequest.GenerationConfig(
                temperature: temperature,
                maxOutputTokens: maxTokens,
            ),
        )
        var request = HttpRequest(
            endpoint,
            method: "POST",
            headers: ["Content-Type": "application/json", "X-goog-api-key": apiKey],
            body: Array(try JSONEncoder().encode(body)),
        )
        request.readTimeout = requestTimeoutSeconds
        request.callTimeout = requestTimeoutSeconds
        request.followRedirects = false
        let response = try await http.send(request)
        guard response.isSuccessful else { throw GeminiFailure(status: response.status) }
        let answer = try JSONDecoder().decode(GeminiResponse.self, from: Data(response.body))
        let text = answer.candidates?.first?.content?.parts?.map { $0.text ?? "" }.joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.flatMap { $0.isEmpty ? nil : $0 }
    }
}

struct GeminiRequest: Codable, Equatable {
    struct Content: Codable, Equatable {
        var parts: [Part]
    }

    struct Part: Codable, Equatable {
        var text: String
    }

    struct GenerationConfig: Codable, Equatable {
        var temperature: Double
        var maxOutputTokens: Int
    }

    var contents: [Content]
    var generationConfig: GenerationConfig
}

struct GeminiResponse: Codable {
    struct Candidate: Codable {
        var content: Content?
    }

    struct Content: Codable {
        var parts: [Part]?
    }

    struct Part: Codable {
        var text: String?
    }

    var candidates: [Candidate]?
}
