import CoreStorageApi
import SdkApi
import SdkSession
import SwiftMultiplatformHttp
import XCTest

final class MediaApisTests: XCTestCase {
    func testTheDeviceIdIsMadeOnceFromTheModelAndKept() throws {
        let setup = try SessionSetup()
        let identity = AppIdentity(
            version: "1.0",
            platform: "Linux",
            deviceName: "Google TV Streamer",
        )
        let id = DeviceIdentity(deviceStore: setup.devices, appIdentity: identity).id
        XCTAssertTrue(id.hasPrefix("google-tv-streamer-"), id)
        XCTAssertEqual(id.count, "google-tv-streamer-".count + 36)
        XCTAssertEqual(DeviceIdentity(deviceStore: setup.devices, appIdentity: identity).id, id)
    }

    func testEachKindGetsItsApiAndOnlyJellyfinTakesAPassword() throws {
        let setup = try SessionSetup()
        XCTAssertEqual(setup.mediaApis.server(kind: .jellyfin).kind, .jellyfin)
        XCTAssertEqual(setup.mediaApis.server(kind: .plex).kind, .plex)
        XCTAssertNotNil(setup.mediaApis.server(kind: .jellyfin) as? any PasswordSignIn)
        XCTAssertNil(setup.mediaApis.server(kind: .plex) as? any PasswordSignIn)
    }

    func testAWrongPasswordIsARejectedSignInAndTheAppSaysWhoItIs() async throws {
        let setup = try SessionSetup { _ in FakeHttp.Reply("", status: 401) }
        let passwords = try XCTUnwrap(
            setup.mediaApis.server(kind: .jellyfin) as? any PasswordSignIn
        )

        let result = await passwords.signIn(
            server: ServerInfo(name: "Den", version: nil, baseUrl: den),
            name: "someone",
            password: "wrong",
        )

        XCTAssertEqual(result.errorOrNil, .signInRejected(user: "someone"))
        let authorization = try XCTUnwrap(setup.http.requests.first?.headers["Authorization"])
        XCTAssertTrue(authorization.contains("Test+Box"), authorization)
        XCTAssertTrue(authorization.contains("test-box-"), authorization)
        XCTAssertFalse(setup.http.requests[0].url.contains("wrong"))
    }

    func testSearchingTheSameTextTwiceCountsAsTwo() {
        let query = SearchQuery()
        query.update("film", submitted: true)
        query.update("film", submitted: true)
        XCTAssertEqual(
            query.submitted.value,
            SearchSubmission(text: "film", spoken: false, number: 2),
        )
    }
}
