import SdkSession
import SwiftMultiplatformHttp
import XCTest

final class ServerAuthTests: XCTestCase {
    private let headers = ["X-Plex-Token": "token-placeholder"]

    private func signedIn(_ baseUrl: String = "http://plex.example:32400") -> ServerAuth {
        let serverAuth = ServerAuth()
        serverAuth.signedIn(baseUrl: baseUrl, headers: headers)
        return serverAuth
    }

    func testRequestsToTheSignedInServerGetItsHeaders() {
        XCTAssertEqual(
            signedIn().headersFor(url: "http://plex.example:32400/library/metadata/1/thumb/2"),
            headers,
        )
        XCTAssertEqual(signedIn().headersFor(url: "HTTP://PLEX.example:32400?a=1"), headers)
        XCTAssertEqual(
            signedIn("https://plex.example").headersFor(url: "https://plex.example:443/a"),
            headers,
        )
    }

    func testAnotherSchemeHostOrPortGetsNothing() {
        let others = [
            "https://plex.example:32400/a", "http://other.example:32400/a",
            "http://plex.example:8096/a", "http://plex.example/a",
            "http://plex.example:32400@other.example/a",
            "http://other.example\\@plex.example:32400/a",
            "http://plex.example.other.example:32400/a", "plex.example:32400/a", "",
        ]
        for url in others { XCTAssertEqual(signedIn().headersFor(url: url), [:], url) }
    }

    func testNothingAfterSignOut() {
        let serverAuth = signedIn()
        serverAuth.signedOut()
        XCTAssertEqual(serverAuth.headersFor(url: "http://plex.example:32400/a"), [:])
    }

    func testARequestThatSaysWhoItIsFromIsLeftAlone() {
        XCTAssertEqual(
            signedIn()
                .headersFor(url: "http://plex.example:32400/a", present: ["authorization": "x"]),
            [:],
        )
        XCTAssertEqual(
            signedIn()
                .headersFor(url: "http://plex.example:32400/a", present: ["x-plex-token": "x"]),
            [:],
        )
    }

    func testASignedRequestDoesntFollowRedirectsWithTheToken() {
        let signed = signedIn().signed(HttpRequest("http://plex.example:32400/a"))
        XCTAssertEqual(signed.headers["X-Plex-Token"], "token-placeholder")
        XCTAssertFalse(signed.followRedirects)
        let other = signedIn().signed(HttpRequest("http://other.example/a"))
        XCTAssertNil(other.headers["X-Plex-Token"])
        XCTAssertTrue(other.followRedirects)
    }
}
