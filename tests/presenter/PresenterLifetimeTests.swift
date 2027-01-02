import CoreNavigation
import CorePresenter
import SwiftMultiplatformMolecule
import SwiftMultiplatformRuntime
import XCTest

private struct CounterState: UiState {
    var count = 0
    var loaded = false
}

private enum CounterEvent: UiEvent {
    case add
    case watch(String?)
}

/// What the presenter did, outside of it: each composition gets the same one.
@MainActor
private final class Record {
    var visits = 0
    var loads = 0
    var watching: [String] = []
    var holds = false
    private var held: [CheckedContinuation<Void, Never>] = []

    func load() async {
        loads += 1
        if holds { await withCheckedContinuation { held.append($0) } }
    }

    func answer() {
        for waiting in held { waiting.resume() }
        held = []
    }

    /// Until cancelled.
    func watch(_ what: String) async {
        watching.append(what)
        try? await Task.sleep(for: .seconds(60))
        watching.removeAll { $0 == what }
    }
}

/// One of everything: a kept count, a load, a visit counter and a watcher.
private struct CounterPresenter: Presenter {
    let record: Record
    var loadKey = 0

    @Composable
    func present(navigator: any Navigator) -> Screen<CounterState, CounterEvent> {
        let count = rememberRetained { mutableStateOf(0) }
        let loaded = rememberRetained { mutableStateOf(false) }
        let watched = rememberRetained { mutableStateOf(String?.none) }

        StartedEffect(0) { record.visits += 1 }
        StartedOnceEffect(loadKey) {
            await record.load()
            if !Task.isCancelled { loaded.value = true }
        }
        WhileSetEffect(watched.value) { what in await record.watch(what) }

        let eventSink = rememberEventSink { (event: CounterEvent) in
            switch event {
                case .add: count.value += 1
                case .watch(let what): watched.value = what
            }
        }
        return Screen(CounterState(count: count.value, loaded: loaded.value), eventSink)
    }
}

/// A screen without a screen: `cover` puts another screen on top and `show` takes it away. `stop`
/// and a new one with the same owner is a screen that left the composition and came back.
@MainActor
private final class Entry {
    private let lifecycle = Lifecycle(initial: .resumed)
    private let presenter: MoleculePresenter<Screen<CounterState, CounterEvent>>

    init(_ made: CounterPresenter, owner: SimpleViewModelStoreOwner = SimpleViewModelStoreOwner()) {
        let lifecycle = lifecycle
        presenter = presentHeadless {
            var screen: Screen<CounterState, CounterEvent>?
            CompositionLocalProvider(
                LocalViewModelStoreOwner.provides(owner),
                LocalLifecycle.provides(lifecycle),
            ) {
                screen = made.present(navigator: RecordingNavigator())
            }
            return screen!
        }
    }

    var state: CounterState { presenter.currentValue.state }
    var sink: EventSink<CounterEvent> { presenter.currentValue.eventSink }
    func send(_ event: CounterEvent) { sink(event) }
    func cover() { lifecycle.moveTo(.created) }
    func show() { lifecycle.moveTo(.resumed) }
    func stop() { presenter.dispose() }
}

private func settle() async throws { try await Task.sleep(for: .milliseconds(100)) }

/// Pauses until `changed` holds, then once more: on a busy machine one pause is not always enough.
/// If it never holds, the assertion after says so.
@MainActor
private func settle(until changed: () -> Bool) async throws {
    for _ in 0..<1000 where !changed() { try await Task.sleep(for: .milliseconds(5)) }
    try await settle()
}

@MainActor
final class PresenterLifetimeTests: XCTestCase {
    func testStateIsKeptAndTheFirstFrameBackIsAlreadyIt() async throws {
        let record = Record()
        let owner = SimpleViewModelStoreOwner()
        let before = Entry(CounterPresenter(record: record), owner: owner)
        before.send(.add)
        try await settle(until: { before.state == CounterState(count: 1, loaded: true) })
        XCTAssertEqual(before.state, CounterState(count: 1, loaded: true))
        before.stop()
        let after = Entry(CounterPresenter(record: record), owner: owner)
        XCTAssertEqual(after.state, CounterState(count: 1, loaded: true))
        try await settle(until: { record.visits == 2 })
        XCTAssertEqual(record.loads, 1)
        XCTAssertEqual(record.visits, 2)
        after.stop()
    }

    func testALoadCutOffHalfWayRunsAgainAndAFinishedOneDoesNot() async throws {
        let record = Record()
        record.holds = true
        let entry = Entry(CounterPresenter(record: record))
        try await settle(until: { record.loads == 1 })
        XCTAssertFalse(entry.state.loaded)
        entry.cover()
        record.answer()
        try await settle()
        XCTAssertFalse(entry.state.loaded)
        record.holds = false
        entry.show()
        try await settle(until: { entry.state.loaded })
        XCTAssertTrue(entry.state.loaded)
        XCTAssertEqual(record.loads, 2)
        entry.cover()
        entry.show()
        try await settle(until: { record.visits == 3 })
        XCTAssertEqual(record.loads, 2)
        XCTAssertEqual(record.visits, 3)
        entry.stop()
    }

    func testAnotherKeyLoadsAgain() async throws {
        let record = Record()
        let owner = SimpleViewModelStoreOwner()
        for (loaded, loadKey) in [1, 2, 1].enumerated() {
            let entry = Entry(CounterPresenter(record: record, loadKey: loadKey), owner: owner)
            try await settle(until: { record.loads == loaded + 1 })
            entry.stop()
        }
        XCTAssertEqual(record.loads, 3)
    }

    func testAWatcherStopsWhenCoveredWhenItsValueGoesAndStartsOverWhenItChanges() async throws {
        let record = Record()
        let entry = Entry(CounterPresenter(record: record))
        entry.send(.watch("a"))
        try await settle(until: { record.watching == ["a"] })
        XCTAssertEqual(record.watching, ["a"])
        entry.send(.watch("b"))
        try await settle(until: { record.watching == ["b"] })
        XCTAssertEqual(record.watching, ["b"])
        entry.cover()
        try await settle(until: { record.watching == [] })
        XCTAssertEqual(record.watching, [])
        entry.show()
        try await settle(until: { record.watching == ["b"] })
        XCTAssertEqual(record.watching, ["b"])
        entry.send(.watch(nil))
        try await settle(until: { record.watching == [] })
        XCTAssertEqual(record.watching, [])
        entry.stop()
    }

    func testTheSinkIsTheSameOneInEveryState() async throws {
        let entry = Entry(CounterPresenter(record: Record()))
        let first = entry.sink
        entry.send(.add)
        try await settle(until: { entry.state.count == 1 })
        XCTAssertEqual(entry.state.count, 1)
        XCTAssertTrue(entry.sink === first)
        entry.stop()
    }
}
