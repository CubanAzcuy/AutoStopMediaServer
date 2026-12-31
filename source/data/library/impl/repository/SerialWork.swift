import CoreBasics
import SdkApi

/// Work done one at a time, in the order asked. Each runs in its own task, so it finishes even when whoever asked is cancelled (Kotlin's
/// `launchToFinish` behind a mutex).
final class SerialWork: Sendable {
    private let last = Locked<Task<Void, Never>?>(nil)

    @discardableResult
    func run<Value: Sendable>(_ work: @escaping @Sendable () async -> Value) -> Task<Value, Never> {
        last.withLock { last -> Task<Value, Never> in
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
        await last.withLock { $0 }?.value
    }
}
