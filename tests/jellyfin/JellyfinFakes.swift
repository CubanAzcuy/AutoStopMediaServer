import Foundation
import SdkApi
import SdkJellyfin
import SwiftMultiplatformHttp
import XCTest

/// Made-up server, user and token.
enum Made {
    static let address = "http://media.example:8096"
    static let token = "made-up-token"
    static let userId = "11111111222233334444555555555555"
    static let userUuid = "11111111-2222-3333-4444-555555555555"
    static let movieId = "aaaaaaaabbbbccccddddeeeeeeeeeeee"
    static let movieUuid = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
    static let session = Session(
        baseUrl: address,
        accessToken: token,
        user: UserProfile(id: userUuid, name: "Viewer", requiresPin: false),
    )
    static let server = ServerInfo(name: "Home", version: "10.10.0", baseUrl: address)
}

/// A fake server: each path answers with a status and a body; anything else is a 404.
func server(_ routes: [String: (Int, String)]) -> FakeHttp {
    FakeHttp { request in
        let path = request.url.dropFirst(Made.address.count).prefix { $0 != "?" }
        guard let (status, body) = routes["\(request.method) \(path)"] else {
            return FakeHttp.Reply("", status: 404)
        }
        return FakeHttp.Reply(body, status: status)
    }
}

func client(_ http: any HttpClient) -> JellyfinClient {
    JellyfinClient(
        http: http,
        clientVersion: "2.0",
        deviceId: "device-1",
        deviceName: "Living Room TV",
    )
}

/// Counts the sessions ended.
final class Ended: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var times: Int { lock.withLock { count } }
    func add() { lock.withLock { count += 1 } }
}

func library(
    _ http: any HttpClient,
    ended: Ended = Ended(),
    ceiling: RatingCeiling? = nil,
    capabilities: JellyfinCapabilities = .basic,
) -> JellyfinLibraryApi {
    let client = JellyfinClient(
        http: http,
        clientVersion: "2.0",
        deviceId: "device-1",
        deviceName: "Living Room TV",
        capabilities: { capabilities },
    )
    return JellyfinLibraryApi(
        client: client,
        sessionProvider: { Made.session },
        onUnauthorized: { ended.add() },
        ceiling: ceiling,
    )
}

func json(_ request: HttpRequest) -> [String: Any] {
    (try? JSONSerialization.jsonObject(with: Data(request.body ?? [])) as? [String: Any]) ?? [:]
}

func content<Value: Sendable>(
    _ result: ApiResult<Value>,
    file: StaticString = #filePath,
    line: UInt = #line,
) throws -> Value {
    if case .error(let error) = result { XCTFail("\(error)", file: file, line: line) }
    return try result.getOrThrow()
}

func assertNoToken(_ http: FakeHttp, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertFalse(http.requests.isEmpty, file: file, line: line)
    for request in http.requests {
        XCTAssertFalse(request.url.contains(Made.token), request.url, file: file, line: line)
    }
}
