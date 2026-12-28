import Foundation

/// What `load` answers, or nil when it takes longer than `limit`; it carries on either way (Kotlin's `withTimeoutOrNull` around an `await`).
func firstAnswer<Value: Sendable>(of load: Task<Value, Never>, within limit: Duration, clock: any TraktClock) async -> Value? {
    let once = OnceAnswer<Value>()
    return await withCheckedContinuation { continuation in
        once.waiting(continuation)
        let timer = Task {
            try await clock.sleep(for: limit)
            once.answer(nil)
        }
        Task {
            once.answer(await load.value)
            timer.cancel()
        }
    }
}

/// Resumes its continuation with the first answer only.
private final class OnceAnswer<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value?, Never>?

    func waiting(_ continuation: CheckedContinuation<Value?, Never>) {
        lock.withLock { self.continuation = continuation }
    }

    func answer(_ value: Value?) {
        let taken = lock.withLock {
            let taken = continuation
            continuation = nil
            return taken
        }
        taken?.resume(returning: value)
    }
}
