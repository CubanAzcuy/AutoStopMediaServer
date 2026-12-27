import CorePresenter
import SwiftMultiplatformMolecule
import SwiftMultiplatformRuntime
import XCTest

private final class Kept: ViewModel {
    let owner: String
    init(owner: String) {
        self.owner = owner
        super.init()
    }
}

@MainActor
final class RetainedForTests: XCTestCase {
    func testAnotherOwnerStartsEmptyAndTheSameOneKeepsItsState() async throws {
        let owner = mutableStateOf("the owner's session"), entry = SimpleViewModelStoreOwner()
        var seen: [Kept] = []
        let screen = presentHeadless {
            let current = owner.value
            CompositionLocalProvider(LocalViewModelStoreOwner.provides(entry)) {
                RetainedFor(current) { seen.append(viewModel(Kept.self) { Kept(owner: current) }) }
            }
            return current
        }
        let first = try XCTUnwrap(seen.last)
        owner.value = "sub account's session"
        try await Task.sleep(for: .milliseconds(100))
        let second = try XCTUnwrap(seen.last)
        XCTAssertEqual(second.owner, "sub account's session")
        XCTAssertTrue(first.isCleared)
        XCTAssertFalse(second.isCleared)
        entry.viewModelStore.clear()
        XCTAssertTrue(second.isCleared)
        screen.dispose()
    }
}
