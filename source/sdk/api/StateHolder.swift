#if canImport(Darwin)
import Darwin
#elseif canImport(Android)
import Android
#elseif canImport(Glibc)
import Glibc
#elseif canImport(WASILibc)
import WASILibc                // a web page's: it has one thread, and the mutex calls do nothing
#endif

/// A value that can be read now and followed as it changes, as Kotlin's `StateFlow`. Setting a value equal to the current one does nothing. Safe
/// from any thread. A reader that falls behind gets only the newest value.
public final class StateHolder<Value: Equatable & Sendable>: @unchecked Sendable {
    private let lock = UnsafeMutablePointer<pthread_mutex_t>.allocate(capacity: 1)
    private var current: Value
    private var readers: [Int: AsyncStream<Value>.Continuation] = [:]
    private var readersSoFar = 0

    public init(_ value: Value) {
        current = value
        pthread_mutex_init(lock, nil)
    }

    deinit {
        for reader in readers.values { reader.finish() }
        pthread_mutex_destroy(lock)
        lock.deallocate()
    }

    public var value: Value {
        get { locked { current } }
        set { update { $0 = newValue } }
    }

    /// Changes the value in one step, so two changes at once don't lose one.
    public func update(_ change: (inout Value) -> Void) {
        locked {
            var next = current
            change(&next)
            guard next != current else { return }
            current = next
            for reader in readers.values { reader.yield(next) }
        }
    }

    /// The current value, then each new one.
    public var values: AsyncStream<Value> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let id = locked {
                readersSoFar += 1
                readers[readersSoFar] = continuation
                continuation.yield(current)
                return readersSoFar
            }
            continuation.onTermination = { [weak self] _ in self?.remove(id) }
        }
    }

    private func remove(_ id: Int) { locked { readers[id] = nil } }

    private func locked<Result>(_ work: () -> Result) -> Result {
        pthread_mutex_lock(lock)
        defer { pthread_mutex_unlock(lock) }
        return work()
    }
}
