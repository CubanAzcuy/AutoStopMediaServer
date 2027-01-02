// swiftlint:disable line_length - test fixtures and expected output, kept as they are on the wire or the screen
import SdkApi
import SdkJellyfin
import SwiftMultiplatformHttp
import XCTest

final class ServerApiTests: XCTestCase {
    private let signedIn = """
        {"AccessToken":"made-up-token","User":{"Id":"11111111222233334444555555555555","Name":"Viewer","HasPassword":false,"PrimaryImageTag":"t1"}}
        """

    func testAServerSaysItsNameAndVersion() async throws {
        let http = server([
            "GET /System/Info/Public": (200, #"{"ServerName":"Home","Version":"10.10.0"}"#)
        ])
        let info = try content(
            await JellyfinServerApi(client: client(http)).connect(address: " media.example:8096/ ")
        )
        XCTAssertEqual(info, Made.server)
    }

    func testAPageThatIsNoServerIsAnInvalidReply() async {
        let http = server(["GET /System/Info/Public": (200, "<html></html>")])
        let result = await JellyfinServerApi(client: client(http)).connect(address: Made.address)
        guard case .error(.invalidResponse) = result else { return XCTFail("\(result)") }
    }

    func testTheAuthorizationHeaderIsTheSdks() {
        let api = JellyfinClient(
            http: server([:]),
            clientName: "Hour Glass TV",
            clientVersion: "2.0",
            deviceId: "device-1",
            deviceName: " Sam's \"TV\"\nupstairs ",
        )
        XCTAssertEqual(
            api.requestHeaders(accessToken: nil),
            [
                "Authorization":
                    #"MediaBrowser Client="Hour+Glass+TV", Version="2.0", DeviceId="device-1", Device="Sam%27s+%22TV%22+upstairs""#
            ],
        )
        XCTAssertEqual(
            client(server([:])).requestHeaders(accessToken: Made.token)["Authorization"],
            #"MediaBrowser Client="Hour+Glass+TV", Version="2.0", DeviceId="device-1", Device="Living+Room+TV", Token="made-up-token""#,
        )
    }

    func testSignInByName() async throws {
        let http = server(["POST /Users/AuthenticateByName": (200, signedIn)])
        let session = try content(
            await JellyfinServerApi(client: client(http))
                .signIn(server: Made.server, name: "Viewer", password: "secret")
        )
        XCTAssertEqual(session.accessToken, Made.token)
        XCTAssertEqual(session.baseUrl, Made.address)
        XCTAssertEqual(
            session.user,
            UserProfile(
                id: Made.userUuid,
                name: "Viewer",
                requiresPin: false,
                imageUrl: "\(Made.address)/UserImage?userId=\(Made.userUuid)&tag=t1",
            ),
        )
        let request = http.requests[0]
        XCTAssertEqual(json(request)["Username"] as? String, "Viewer")
        XCTAssertEqual(json(request)["Pw"] as? String, "secret")
        XCTAssertFalse(request.headers["Authorization"]!.contains("Token"))
        XCTAssertFalse(request.url.contains("secret"))
    }

    func testAWrongPasswordIsRejected() async {
        let http = server(["POST /Users/AuthenticateByName": (401, "")])
        let result = await JellyfinServerApi(client: client(http))
            .signIn(server: Made.server, name: "Viewer", password: "wrong")
        XCTAssertEqual(result, .error(.signInRejected(user: "Viewer")))
    }

    func testNetworkFailures() async {
        let refused = FakeHttp { _ in throw HttpError.network("Connection refused") }
        let unreachable = await JellyfinServerApi(client: client(refused))
            .signIn(server: Made.server, name: "Viewer", password: "x")
        XCTAssertEqual(
            unreachable,
            .error(.unreachable(address: Made.address, cause: "Connection refused")),
        )
        let slow = FakeHttp { _ in throw HttpError.timeout }
        let timedOut = await JellyfinServerApi(client: client(slow)).connect(address: Made.address)
        guard case .error(.timeout) = timedOut else { return XCTFail("\(timedOut)") }
    }

    func testQuickConnectGivesACode() async throws {
        let http = server([
            "POST /QuickConnect/Initiate": (
                200, #"{"Code":"123456","Secret":"s3","Authenticated":false}"#,
            )
        ])
        let challenge = try content(
            await JellyfinServerApi(client: client(http)).startSignIn(server: Made.server)
        )
        XCTAssertEqual(
            challenge,
            SignInChallenge(
                code: "123456",
                pollId: "s3",
                url: "\(Made.address)/web/#/quickconnect",
                serverUrl: Made.address,
            ),
        )
    }

    func testQuickConnectWithNoServerIsNotConnected() async {
        let result = await JellyfinServerApi(client: client(server([:]))).startSignIn(server: nil)
        XCTAssertEqual(result, .error(.notConnected))
    }

    func testQuickConnectWaits() async throws {
        let http = server([
            "GET /QuickConnect/Connect": (
                200, #"{"Code":"123456","Secret":"s3","Authenticated":false}"#,
            )
        ])
        let session = try content(
            await JellyfinServerApi(client: client(http)).checkSignIn(challenge: challenge)
        )
        XCTAssertNil(session)
        XCTAssertEqual(
            http.requests.map(\.url),
            ["\(Made.address)/QuickConnect/Connect?secret=s3"],
        )
    }

    func testQuickConnectApproved() async throws {
        let http = server([
            "GET /QuickConnect/Connect": (200, #"{"Authenticated":true}"#),
            "POST /Users/AuthenticateWithQuickConnect": (200, signedIn),
        ])
        let session = try content(
            await JellyfinServerApi(client: client(http)).checkSignIn(challenge: challenge)
        )
        XCTAssertEqual(session?.accessToken, Made.token)
        XCTAssertEqual(session?.user?.name, "Viewer")
        XCTAssertEqual(json(http.requests[1])["Secret"] as? String, "s3")
        assertNoToken(http)
    }

    func testQuickConnectExpired() async {
        let result = await JellyfinServerApi(client: client(server([:])))
            .checkSignIn(challenge: challenge)
        XCTAssertEqual(result, .error(.notFound()))
    }

    private var challenge: SignInChallenge {
        SignInChallenge(code: "123456", pollId: "s3", serverUrl: Made.address)
    }
}
