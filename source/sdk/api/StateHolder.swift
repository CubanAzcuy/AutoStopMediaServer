/// A value that can be read now and followed as it changes, as Kotlin's `StateFlow`. Setting a
/// value equal to the current one does nothing. Safe from any thread. A reader that falls behind
/// gets only the newest value.
public final class StateHolder<Value: Equatable & Sendable>: Sendable {
    private let state: Locked<State>

    private struct State: Sendable {
        var current: Value
        var readers: [Int: Reader] = [:]
        var readersSoFar = 0
        /// A thread is in `deliver`.
        var delivering = false
    }

    private struct Reader: Sendable {
        let continuation: AsyncStream<Value>.Continuation
        /// What it was last given; nil: nothing yet.
        var given: Value?
    }

    public init(_ value: Value) {
        state = Locked(State(current: value))
    }

    deinit {
        let readers = state.withLock { Array($0.readers.values) }
        for reader in readers { reader.continuation.finish() }
    }

    public var value: Value {
        get { state.withLock { $0.current } }
        set { update { $0 = newValue } }
    }

    /// Changes the value in one step, so two changes at once don't lose one.
    public func update(_ change: (inout Value) -> Void) {
        state.withLock { state in
            var next = state.current
            change(&next)
            state.current = next
        }
        deliver()
    }

    /// The current value, then each new one.
    public var values: AsyncStream<Value> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let id = state.withLock { state in
                state.readersSoFar += 1
                state.readers[state.readersSoFar] = Reader(continuation: continuation)
                return state.readersSoFar
            }
            continuation.onTermination = { [weak self] _ in self?.remove(id) }
            deliver()
        }
    }

    /// Gives the newest value to each reader that doesn't have it, until there is none left.
    ///
    /// Nothing is yielded under the lock: yielding waits for the reading task's own lock, which a
    /// thread that cancels that task holds while `remove` waits for ours. One thread delivers at a
    /// time, so no reader gets an older value after a newer one; a change made meanwhile is taken
    /// up by that thread's next round.
    private func deliver() {
        let isTaken = state.withLock { state in
            defer { state.delivering = true }
            return state.delivering
        }
        guard !isTaken else { return }
        while true {
            let (newest, behind) = state.withLock { state in
                let behind = state.readers.filter { $0.value.given != state.current }
                for id in behind.keys { state.readers[id]?.given = state.current }
                if behind.isEmpty { state.delivering = false }
                return (state.current, behind.values.map(\.continuation))
            }
            if behind.isEmpty { return }
            for reader in behind { reader.yield(newest) }
        }
    }

    private func remove(_ id: Int) { state.withLock { $0.readers[id] = nil } }
}
