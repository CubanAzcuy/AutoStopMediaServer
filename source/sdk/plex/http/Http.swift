import Foundation
import SwiftMultiplatformHttp

/// Server endpoints wrap their payload in "MediaContainer"; plex.tv endpoints do not.
struct PlexEnvelope<Content: Decodable & Sendable>: Decodable, Sendable {
    var mediaContainer: Content

    enum CodingKeys: String, CodingKey {
        case mediaContainer = "MediaContainer"
    }
}

extension PlexApiClient {
    func fetch<Content: Decodable & Sendable>(_ url: HttpUrl) async throws -> PlexResponse<Content> {
        try decoded(try await answer(url, method: "GET"))
    }

    func send<Content: Decodable & Sendable>(_ url: HttpUrl) async throws -> PlexResponse<Content> {
        try decoded(try await answer(url, method: "POST"))
    }

    /// For the calls whose answer isn't JSON (often empty).
    func fetchText(_ url: HttpUrl) async throws -> PlexResponse<String> {
        let response = try await answer(url, method: "GET")
        return PlexResponse(content: response.text, status: response.status)
    }

    func fetchContainer<Content: Decodable & Sendable>(_ url: HttpUrl) async throws -> PlexResponse<Content> {
        let envelope: PlexResponse<PlexEnvelope<Content>> = try await fetch(url)
        return envelope.map { $0.mediaContainer }
    }

    private func answer(_ url: HttpUrl, method: String) async throws -> HttpResponse {
        let response = try await plex.http.send(request(url, method: method))
        try checkSuccess(response)
        return response
    }

    private func decoded<Content: Decodable & Sendable>(_ response: HttpResponse) throws -> PlexResponse<Content> {
        PlexResponse(content: try JSONDecoder().decode(Content.self, from: Data(response.body)), status: response.status)
    }
}

/// The message names no address: a plex.direct name has the server's IP in it.
func checkSuccess(_ response: HttpResponse) throws {
    if !response.isSuccessful {
        throw PlexException(message: "Plex returned \(response.status)", status: response.status)
    }
}
