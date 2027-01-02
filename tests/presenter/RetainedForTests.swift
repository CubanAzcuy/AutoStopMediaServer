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
        let owner = mutableStateOf("the owner's session")
        let entry = SimpleViewModelStoreOwner()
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
        // The new owner is composed a little later: on a busy machine one fixed pause is not always
        // enough.
        for _ in 0..<1000 where seen.last?.owner != "sub account's session" {
            try await Task.sleep(for: .milliseconds(5))
        }
        let second = try XCTUnwrap(seen.last)
        XCTAssertEqual(second.owner, "sub account's session")
        XCTAssertTrue(first.isCleared)
        XCTAssertFalse(second.isCleared)
        entry.viewModelStore.clear()
        XCTAssertTrue(second.isCleared)
        screen.dispose()
    }
}
