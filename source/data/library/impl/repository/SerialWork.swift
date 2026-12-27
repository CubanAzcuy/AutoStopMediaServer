import Foundation

/// Work done one at a time, in the order asked. Each runs in its own task, so it finishes even when whoever asked is cancelled (Kotlin's
/// `launchToFinish` behind a mutex).
final class SerialWork: @unchecked Sendable {
    private let lock = NSLock()
    private var last: Task<Void, Never>?

    @discardableResult
    func run<Value: Sendable>(_ work: @escaping @Sendable () async -> Value) -> Task<Value, Never> {
        lock.withLock {
            let previous = last
            let task = Task {
                await previous?.value
                return await work()
            }
            last = Task { _ = await task.value }
            return task
        }
    }

    /// Waits for everything asked so far.
    func finished() async {
        await lock.withLock { last }?.value
    }
}
