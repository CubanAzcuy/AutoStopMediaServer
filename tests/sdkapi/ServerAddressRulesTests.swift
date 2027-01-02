import SdkApi
import XCTest

final class ServerAddressRulesTests: XCTestCase {
    func testAnHttpsPageRefusesOnlyHttpServers() {
        let rules = PageServerAddresses(isHttpsPage: true, redirectCause: "it redirects")
        XCTAssertNotNil(rules.refusal(for: "http://den.media.example"))
        XCTAssertNotNil(rules.refusal(for: "HTTP://den.media.example"))
        XCTAssertNil(rules.refusal(for: "https://den.media.example"))
    }

    func testAnHttpPageAndAnAppTryEveryAddress() {
        XCTAssertNil(
            PageServerAddresses(isHttpsPage: false, redirectCause: "it redirects")
                .refusal(for: "http://den.media.example")
        )
        XCTAssertNil(EveryServerAddress().refusal(for: "http://den.media.example"))
    }

    func testAPageSaysThatAnAddressRedirects() {
        let rules = PageServerAddresses(isHttpsPage: false, redirectCause: "it redirects")
        let redirected = rules.explanation(
            of: .unreachable(address: "http://den.media.example", cause: "it redirects")
        )
        XCTAssertEqual(
            redirected,
            """
            http://den.media.example redirects to another address. Enter the final address, the \
            one your browser ends up on.
            """,
        )
        let silent = rules.explanation(
            of: .unreachable(address: "http://den.media.example", cause: "no answer")
        )
        XCTAssertTrue(
            silent.hasPrefix("Couldn't reach http://den.media.example. If that address redirects"),
            silent,
        )
        XCTAssertTrue(
            silent.hasSuffix(
                "may also be blocking your home network: try the address in a new tab."
            ),
            silent,
        )
        XCTAssertEqual(rules.explanation(of: .unauthorized), ApiError.unauthorized.message)
    }

    func testAnAppSaysWhatTheErrorSays() {
        let error = ApiError.unreachable(
            address: "http://den.media.example",
            cause: "it redirects",
        )
        XCTAssertEqual(EveryServerAddress().explanation(of: error), error.message)
    }
}
