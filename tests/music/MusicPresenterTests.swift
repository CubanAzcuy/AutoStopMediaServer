import FeatureShellFakes
import XCTest

@testable import FeatureMusicImpl

@MainActor
final class MusicPresenterTests: XCTestCase {
    func testStartLoadsScreen() async throws {
        let screen = PresenterTester { MusicPresenter() }
        let state = try await screen.state { $0.opened }
        XCTAssertEqual(state.title, "Music")
    }
}
