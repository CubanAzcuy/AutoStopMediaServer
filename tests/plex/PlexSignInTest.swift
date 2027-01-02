import SdkApi
import SwiftMultiplatformHttp
import XCTest

@testable import SdkPlex

final class PlexSignInTest: XCTestCase {
    private static let waitingPin = #"{"id": 42, "code": "WXYZ", "authToken": null}"#
    private static let approvedPin =
        #"{"id": 42, "code": "WXYZ", "authToken": "token-placeholder"}"#
    private static let account =
        #"{"id": 7, "username": "viewer", "title": "Viewer", "thumb": "https://images.example/7.png"}"#

    private let challenge = SignInChallenge(
        code: "WXYZ",
        pollId: "42",
        url: "https://plex.tv/link",
    )

    func testPlexSignsInToTheAccountFirst() {
        XCTAssertEqual(api(fakePlex([:])).signInFlow, .accountFirst)
        XCTAssertEqual(api(fakePlex([:])).kind, .plex)
    }

    func testACodeIsIssued() async {
        let http = fakePlex(["/api/v2/pins": FakeHttp.Reply(Self.waitingPin, status: 201)])

        let result = await api(http).startSignIn(server: nil)

        XCTAssertEqual(result, .content(challenge))
        XCTAssertEqual(http.requests.map(\.method), ["POST"])
        XCTAssertEqual(http.requests.map(\.url), ["https://plex.tv/api/v2/pins"])
        XCTAssertEqual(
            http.requests.first?.headers["X-Plex-Client-Identifier"],
            "looking-glass-tv-android",
        )
        XCTAssertEqual(http.requests.first?.headers["Accept"], "application/json")
        XCTAssertNil(http.requests.first?.headers["X-Plex-Token"])
    }

    func testStillWaiting() async {
        let http = fakePlex(["/api/v2/pins/42": FakeHttp.Reply(Self.waitingPin)])

        let result = await api(http).checkSignIn(challenge: challenge)

        XCTAssertEqual(result, .content(nil))
        XCTAssertEqual(http.requests.count, 1)
    }

    func testSignedIn() async {
        let http = fakePlex([
            "/api/v2/pins/42": FakeHttp.Reply(Self.approvedPin),
            "/api/v2/user": FakeHttp.Reply(Self.account),
        ])

        let result = await api(http).checkSignIn(challenge: challenge)

        let user = UserProfile(
            id: "7",
            name: "Viewer",
            requiresPin: false,
            imageUrl: "https://images.example/7.png",
        )
        XCTAssertEqual(
            result,
            .content(
                Session(baseUrl: "https://plex.tv", accessToken: "token-placeholder", user: user)
            ),
        )
        XCTAssertEqual(http.requests.last?.headers["X-Plex-Token"], "token-placeholder")
    }

    func testAnExpiredCodeIsNotFound() async {
        let result = await api(fakePlex([:])).checkSignIn(challenge: challenge)

        XCTAssertEqual(result.errorOrNil, .notFound())
    }

    func testNetworkFailures() async {
        let down = FakeHttp { _ in throw HttpError.network("connection refused") }
        let slow = FakeHttp { _ in throw HttpError.timeout }
        let insecure = FakeHttp { _ in throw HttpError.network("SSL handshake failed") }

        let unreachable = await api(down).startSignIn(server: nil)
        let timedOut = await api(slow).checkSignIn(challenge: challenge)
        let untrusted = await api(insecure).startSignIn(server: nil)

        XCTAssertEqual(
            unreachable.errorOrNil,
            .unreachable(address: nil, cause: "connection refused"),
        )
        XCTAssertEqual(timedOut.errorOrNil, .timeout())
        XCTAssertEqual(untrusted.errorOrNil, .insecureConnection(cause: "SSL handshake failed"))
    }

    func testAnUnreadableReplyIsAnInvalidResponse() async {
        let result = await api(fakePlex(["/api/v2/pins": FakeHttp.Reply("<html>")]))
            .startSignIn(server: nil)

        guard case .invalidResponse = result.errorOrNil else {
            return XCTFail("not an invalid response")
        }
    }

    func testTheAccountsServersBestAddressFirst() async {
        let http = fakePlex(["/api/v2/resources": FakeHttp.Reply(PlexSamples.resources)])
        let account = Session(baseUrl: PLEX_TV_BASE, accessToken: "account-placeholder", user: nil)

        let result = await api(http).accountServers(account: account)

        XCTAssertEqual(
            result,
            .content([
                AccountServer(
                    id: "server-placeholder",
                    name: "Attic Server",
                    owned: true,
                    addresses: [
                        "https://attic.plex.example:32400", "http://192.0.2.10:32400",
                        "https://relay.plex.example",
                    ],
                    accessToken: "token-placeholder",
                )
            ]),
        )
        XCTAssertEqual(
            http.requests.first?.url,
            "https://plex.tv/api/v2/resources?includeHttps=1&includeRelay=1",
        )
        XCTAssertEqual(http.requests.first?.headers["X-Plex-Token"], "account-placeholder")
    }

    func testTheFirstAddressThatAnswersIsUsed() async {
        let http = FakeHttp { request in
            if request.url.hasPrefix("https://silent.example") { throw HttpError.timeout }
            return FakeHttp.Reply(PlexSamples.identity)
        }
        let server = AccountServer(
            id: "1",
            name: "Attic Server",
            owned: true,
            addresses: ["https://silent.example", "http://plex.example:32400"],
            accessToken: "server-placeholder",
        )
        let account = Session(baseUrl: PLEX_TV_BASE, accessToken: "account-placeholder", user: nil)

        let result = await api(http).connect(account: account, server: server)

        XCTAssertEqual(
            result.contentOrNil?.server,
            ServerInfo(
                name: "Attic Server",
                version: "1.41.0.1234-abcdef",
                baseUrl: "http://plex.example:32400",
            ),
        )
        XCTAssertEqual(result.contentOrNil?.session.accessToken, "server-placeholder")
        XCTAssertEqual(http.requests.map(\.callTimeout).count, 2)
        XCTAssertTrue(http.requests.allSatisfy { ($0.callTimeout ?? 99) <= 4 })
    }

    func testNoAddressAnswering() async {
        let server = AccountServer(
            id: "1",
            name: "Attic Server",
            owned: true,
            addresses: ["http://plex.example:32400"],
            accessToken: "t",
        )

        let result = await api(fakePlex([:])).connect(account: session, server: server)

        XCTAssertEqual(result.errorOrNil, .unreachable(address: "Attic Server"))
    }

    func testATypedAddressConnectsWithoutAName() async {
        let http = fakePlex([
            "/identity": FakeHttp.Reply(PlexSamples.identity),
            "/": FakeHttp.Reply("", status: 401),
        ])

        let result = await api(http).connect(address: " plex.example:32400/ ")

        XCTAssertEqual(
            result,
            .content(
                ServerInfo(
                    name: "Plex server",
                    version: "1.41.0.1234-abcdef",
                    baseUrl: "http://plex.example:32400",
                )
            ),
        )
    }

    private func api(_ http: any HttpClient) -> PlexServerApi {
        PlexServerApi(client: client(http))
    }
}
