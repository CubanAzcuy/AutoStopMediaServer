// swiftlint:disable line_length - test fixtures and expected output, kept as they are on the wire or the screen
import DataLibraryApi
import Foundation
import SwiftMultiplatformHttp
import XCTest

@testable import IntegrationsTraktImpl

private let tokensJson =
    #"{"access_token":"a1","refresh_token":"r1","expires_in":86400,"token_type":"bearer"}"#
private let code = TraktDeviceCode(
    deviceCode: "device",
    userCode: "ABCD1234",
    verificationUrl: "https://trakt.tv/activate",
    intervalSeconds: 5,
    expiresInSeconds: 600,
)

private func client(_ http: FakeHttp, secret: String = "") -> TraktClient {
    TraktClient(traktKeys: TraktKeys(clientId: "app-id", clientSecret: secret), http: http)
}

private func replying(_ text: String, status: Int = 200) -> FakeHttp {
    FakeHttp { _ in FakeHttp.Reply(text, status: status) }
}

private func json(_ request: HttpRequest?) throws -> NSDictionary {
    let body = try XCTUnwrap(request?.body)
    return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(body)) as? NSDictionary)
}

/// What `block` throws, which must be a `TraktException`.
private func failure(_ block: () async throws -> Void) async -> TraktException? {
    do {
        try await block()
        XCTFail("it didn't fail")
    } catch {
        return error as? TraktException
    }
    return nil
}

final class TraktClientTests: XCTestCase {
    func testConfiguredNeedsAClientId() {
        XCTAssertTrue(client(replying("")).configured)
        XCTAssertFalse(
            TraktClient(traktKeys: TraktKeys(clientId: " "), http: replying("")).configured
        )
    }

    func testStartingDeviceSignInSendsTheClientId() async throws {
        let http = replying(
            #"{"device_code":"d","user_code":"U","verification_url":"https://trakt.tv/activate","expires_in":600,"interval":5}"#
        )
        let answer = try await client(http).startDeviceAuth()
        XCTAssertEqual(
            answer,
            TraktDeviceCode(
                deviceCode: "d",
                userCode: "U",
                verificationUrl: "https://trakt.tv/activate",
                intervalSeconds: 5,
                expiresInSeconds: 600,
            ),
        )
        let request = try XCTUnwrap(http.requests.first)
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.url, "https://api.trakt.tv/oauth/device/code")
        XCTAssertEqual(request.headers["trakt-api-version"], "2")
        XCTAssertEqual(request.headers["trakt-api-key"], "app-id")
        XCTAssertEqual(request.headers["Content-Type"], "application/json")
        XCTAssertNil(request.headers["Authorization"])
        XCTAssertEqual(try json(request), ["client_id": "app-id"])
    }

    func testPollingSendsTheSecretOnlyWhenThereIsOne() async throws {
        let without = replying(tokensJson)
        let tokens = try await client(without).pollDeviceAuth(code: code)
        XCTAssertEqual(
            tokens,
            TraktTokens(accessToken: "a1", refreshToken: "r1", expiresInSeconds: 86400),
        )
        XCTAssertEqual(
            try json(without.requests.first),
            ["code": "device", "client_id": "app-id"],
        )
        XCTAssertEqual(without.requests.first?.url, "https://api.trakt.tv/oauth/device/token")

        let with = replying(tokensJson)
        _ = try await client(with, secret: "shh").pollDeviceAuth(code: code)
        XCTAssertEqual(
            try json(with.requests.first),
            ["code": "device", "client_id": "app-id", "client_secret": "shh"],
        )
    }

    func testPollAnswers() async throws {
        let pending = try await client(replying("", status: 400)).pollDeviceAuth(code: code)
        XCTAssertNil(pending)
        let slow = await failure {
            _ = try await client(replying("", status: 429)).pollDeviceAuth(code: code)
        }
        XCTAssertEqual(slow, .slowDown)
        let denied = await failure {
            _ = try await client(replying("", status: 418)).pollDeviceAuth(code: code)
        }
        XCTAssertEqual(denied, .failed("Access denied by user"))
    }

    func testRefreshing() async throws {
        let http = replying(tokensJson)
        let tokens = try await client(http).refresh(refreshToken: "old")
        XCTAssertEqual(tokens.accessToken, "a1")
        XCTAssertEqual(http.requests.first?.url, "https://api.trakt.tv/oauth/token")
        XCTAssertEqual(
            try json(http.requests.first),
            ["refresh_token": "old", "client_id": "app-id", "grant_type": "refresh_token"],
        )

        let revoked = await failure {
            _ = try await client(replying(#"{"error":"invalid_grant"}"#, status: 401))
                .refresh(refreshToken: "old")
        }
        XCTAssertEqual(revoked, .revoked)
        let wrongApp = await failure {
            _ = try await client(replying(#"{"error":"invalid_client"}"#, status: 401))
                .refresh(refreshToken: "old")
        }
        XCTAssertEqual(wrongApp, .failed("Trakt returned 401"))
    }

    func testTheUsernameIsAskedWithTheTokenInAHeader() async throws {
        let http = replying(#"{"user":{"username":"viewer","private":false}}"#)
        let name = try await client(http).username(accessToken: "a1")
        XCTAssertEqual(name, "viewer")
        let request = try XCTUnwrap(http.requests.first)
        XCTAssertEqual(request.method, "GET")
        XCTAssertEqual(request.url, "https://api.trakt.tv/users/settings")
        XCTAssertEqual(request.headers["Authorization"], "Bearer a1")
        XCTAssertEqual(request.headers["trakt-api-key"], "app-id")
    }

    func testScrobblingAMovieAndAnEpisode() async throws {
        let http = replying("{}", status: 201)
        try await client(http)
            .scrobble(
                accessToken: "a1",
                action: .start,
                media: .movie(TraktIds(tmdb: 603, imdb: "tt0133093")),
                progressPercent: 12.5,
            )
        try await client(http)
            .scrobble(
                accessToken: "a1",
                action: .stop,
                media: .episode(show: TraktIds(tvdb: 121361), season: 1, number: 3),
                progressPercent: 90,
            )
        XCTAssertEqual(
            http.requests.map(\.url),
            ["https://api.trakt.tv/scrobble/start", "https://api.trakt.tv/scrobble/stop"],
        )
        XCTAssertEqual(
            try json(http.requests.first),
            ["movie": ["ids": ["tmdb": 603, "imdb": "tt0133093"]], "progress": 12.5],
        )
        XCTAssertEqual(
            try json(http.requests.last),
            [
                "show": ["ids": ["tvdb": 121361]], "episode": ["season": 1, "number": 3],
                "progress": 90,
            ],
        )
    }

    func testHistoryGroupsEpisodesByShowAndSeason() async throws {
        let http = replying("{}")
        let show = TraktIds(tmdb: 1399)
        let media: [TraktMedia] = [
            matrix, .episode(show: show, season: 1, number: 1),
            .episode(show: show, season: 2, number: 1),
            .episode(show: show, season: 1, number: 2),
        ]
        try await client(http).addToHistory(accessToken: "a1", media: media)
        try await client(http).removeFromHistory(accessToken: "a1", media: [matrix])
        XCTAssertEqual(
            http.requests.map(\.url),
            ["https://api.trakt.tv/sync/history", "https://api.trakt.tv/sync/history/remove"],
        )
        XCTAssertEqual(
            try json(http.requests.first),
            [
                "movies": [["ids": ["tmdb": 603]]],
                "shows": [
                    [
                        "ids": ["tmdb": 1399],
                        "seasons": [
                            ["number": 1, "episodes": [["number": 1], ["number": 2]]],
                            ["number": 2, "episodes": [["number": 1]]],
                        ],
                    ]
                ],
            ],
        )
        XCTAssertEqual(
            try json(http.requests.last),
            ["movies": [["ids": ["tmdb": 603]]], "shows": []],
        )
    }

    func testWatchedReadsEveryPage() async throws {
        let http = FakeHttp { request in
            if request.url.contains("/sync/watched/shows") {
                return FakeHttp.Reply(
                    #"[{"show":{"ids":{"trakt":1,"tvdb":121361}},"seasons":[{"number":1,"episodes":[{"number":1,"plays":1}]}]},"#
                        + #"{"show":{"ids":{"tmdb":5}}}]"#
                )
            }
            let second = request.url.hasSuffix("?page=2")
            let text =
                second
                ? #"[{"movie":{"ids":{"tmdb":604,"imdb":null}}}]"#
                : #"[{"movie":{"ids":{"tmdb":603,"slug":"x"}}}]"#
            return FakeHttp.Reply(
                status: 200,
                headers: ["x-pagination-page-count": "2"],
                chunks: [Array(text.utf8)],
            )
        }
        let watched = try await client(http).watched(accessToken: "a1")
        XCTAssertTrue(watched.has(matrix))
        XCTAssertTrue(watched.has(.movie(TraktIds(tmdb: 604))))
        XCTAssertTrue(watched.has(.episode(show: TraktIds(tvdb: 121361), season: 1, number: 1)))
        XCTAssertFalse(watched.has(.episode(show: TraktIds(tvdb: 121361), season: 1, number: 2)))
        XCTAssertEqual(
            http.requests.map(\.url),
            [
                "https://api.trakt.tv/sync/watched/movies",
                "https://api.trakt.tv/sync/watched/movies?page=2",
                "https://api.trakt.tv/sync/watched/shows",
            ],
        )
        XCTAssertTrue(
            http.requests.allSatisfy {
                $0.headers["Authorization"] == "Bearer a1" && !$0.url.contains("a1")
            }
        )
    }

    func testFailuresAreTraktExceptionsWithoutAddresses() async {
        let offline = FakeHttp { _ in throw HttpError.network("could not reach 10.0.0.1") }
        let network = await failure { _ = try await client(offline).username(accessToken: "a1") }
        XCTAssertEqual(network, .failed("Trakt request failed: no connection"))
        let slow = FakeHttp { _ in throw HttpError.timeout }
        let timeout = await failure { _ = try await client(slow).startDeviceAuth() }
        XCTAssertEqual(timeout, .failed("Trakt request failed: timed out"))
        let odd = await failure { _ = try await client(replying("<html>")).startDeviceAuth() }
        XCTAssertEqual(odd, .failed("Trakt request failed: unexpected answer"))
        let refused = await failure {
            try await client(replying("", status: 503))
                .addToHistory(accessToken: "a1", media: [matrix])
        }
        XCTAssertEqual(refused, .failed("Trakt returned 503"))
    }
}
