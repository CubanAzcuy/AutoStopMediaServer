import SdkApi
import XCTest

final class ServerAddressRulesTests: XCTestCase {
    func testAnHttpsPageRefusesOnlyHttpServers() {
        let rules = PageServerAddresses(isHttpsPage: true)
        XCTAssertNotNil(rules.refusal(for: "http://den.media.example"))
        XCTAssertNotNil(rules.refusal(for: "HTTP://den.media.example"))
        XCTAssertNil(rules.refusal(for: "https://den.media.example"))
    }

    func testAnHttpPageAndAnAppTryEveryAddress() {
        XCTAssertNil(PageServerAddresses(isHttpsPage: false).refusal(for: "http://den.media.example"))
        XCTAssertNil(EveryServerAddress().refusal(for: "http://den.media.example"))
    }
}
