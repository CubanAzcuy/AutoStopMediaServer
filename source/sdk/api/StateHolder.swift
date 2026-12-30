#if canImport(Darwin)
import Darwin
#elseif canImport(Android)
import Android
#elseif canImport(Glibc)
import Glibc
#endif

/// A value that can be read now and followed as it changes, as Kotlin's `StateFlow`. Setting a value equal to the current one does nothing. Safe
/// from any thread. A reader that falls behind gets only the newest value.
public final class StateHolder<Value: Equatable & Sendable>: @unchecked Sendable {
    private let lock = StateLock()
    private var current: Value
    private var readers: [Int: AsyncStream<Value>.Continuation] = [:]
    private var readersSoFar = 0

    public init(_ value: Value) {
        current = value
    }

    deinit {
        for reader in readers.values { reader.finish() }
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

    private func locked<Result>(_ work: () -> Result) -> Result { lock.locked(work) }
}

// A compile condition and no interface: it is the C library that differs, and SdkApi has no platform folders.
#if os(WASI)
/// A web page has one thread.
private struct StateLock {
    func locked<Result>(_ work: () -> Result) -> Result { work() }
}
#else
private final class StateLock {
    private let mutex = UnsafeMutablePointer<pthread_mutex_t>.allocate(capacity: 1)

    init() { pthread_mutex_init(mutex, nil) }

    deinit {
        pthread_mutex_destroy(mutex)
        mutex.deallocate()
    }

    func locked<Result>(_ work: () -> Result) -> Result {
        pthread_mutex_lock(mutex)
        defer { pthread_mutex_unlock(mutex) }
        return work()
    }
}
#endif
