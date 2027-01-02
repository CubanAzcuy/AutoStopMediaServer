import SdkApi
import XCTest

final class ApiErrorTests: XCTestCase {
    func testStatusCodes() {
        XCTAssertEqual(ApiError.fromStatus(401), .unauthorized)
        XCTAssertEqual(ApiError.fromStatus(403), .forbidden)
        XCTAssertEqual(ApiError.fromStatus(404), .notFound())
        XCTAssertEqual(ApiError.fromStatus(404, what: "Library"), .notFound(what: "Library"))
        XCTAssertEqual(ApiError.fromStatus(503), .serverError(status: 503))
        XCTAssertEqual(ApiError.fromStatus(418), .httpStatus(status: 418))
    }

    func testParsingAndThrownErrors() {
        let unreadable = DecodingError.dataCorrupted(
            .init(codingPath: [], debugDescription: "bad json")
        )
        guard case .invalidResponse = ApiError.fromNetwork(unreadable) else {
            return XCTFail("not an invalid response")
        }
        XCTAssertEqual(ApiError.fromNetwork(ApiError.forbidden), .forbidden)
        XCTAssertNil(ApiError.fromNetwork(CancellationError()))
    }

    func testAFailedConnectionIsReadFromItsWords() {
        XCTAssertEqual(
            ApiError.fromNetworkMessage("Connection refused", address: "http://x"),
            .unreachable(address: "http://x", cause: "Connection refused"),
        )
        XCTAssertEqual(
            ApiError.fromNetworkMessage("SSL connect error"),
            .insecureConnection(cause: "SSL connect error"),
        )
        XCTAssertEqual(
            ApiError.fromNetworkMessage("The certificate for this server is invalid."),
            .insecureConnection(cause: "The certificate for this server is invalid."),
        )
    }

    func testMessages() {
        XCTAssertEqual(ApiError.unreachable(address: nil).message, "Couldn't reach the server")
        XCTAssertEqual(ApiError.notFound().message, "That wasn't found")
        XCTAssertEqual(ApiError.signInRejected(user: "kid").message, "Couldn't sign in as kid")
        XCTAssertEqual(ApiError.signInRejected().message, "Sign-in was rejected")
        XCTAssertEqual(ApiError.unknown(cause: "").message, "Something went wrong")
    }

    func testResultHelpers() async {
        let ok = ApiResult<Int>.content(2)
        let bad = ApiResult<Int>.error(.unauthorized)
        XCTAssertEqual(ok.map { $0 * 2 }.contentOrNil, 4)
        XCTAssertNil(bad.map { $0 * 2 }.contentOrNil)
        let next: ApiResult<Int> = bad.then { .content($0 + 1) }
        XCTAssertEqual(next.errorOrNil, .unauthorized)
        XCTAssertEqual(ok.fold(onContent: { $0 }, onError: { _ in 0 }), 2)
        XCTAssertThrowsError(try bad.getOrThrow()) {
            XCTAssertEqual($0 as? ApiError, .unauthorized)
        }
        var ended = 0
        _ = await ok.onUnauthorized { ended += 1 }
        _ = await ApiResult<Int>.error(.forbidden).onUnauthorized { ended += 1 }
        _ = await bad.onUnauthorized { ended += 1 }
        XCTAssertEqual(ended, 1)
    }
}
