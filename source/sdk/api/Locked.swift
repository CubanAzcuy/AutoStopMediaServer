#if canImport(Darwin)
import Darwin
#elseif canImport(Android)
import Android
#elseif canImport(Glibc)
import Glibc
#endif

// A compile condition and no interface: it is the C library that differs, and SdkApi has no
// platform folders.
#if os(WASI)
/// A value only one thread at a time gets at, so a class that keeps its changing state here is
/// `Sendable` and the compiler checks it. It is `Synchronization.Mutex`, which needs a newer iOS
/// and macOS than the app runs on. The lock isn't recursive: don't take it again inside `work`.
public final class Locked<Value: Sendable>: @unchecked Sendable {
    /// A web page has one thread, and WASI's C library has no mutex calls.
    private var value: Value

    public init(_ value: Value) { self.value = value }

    public func withLock<Result: Sendable>(_ work: (inout Value) -> Result) -> Result {
        work(&value)
    }
}
#else
/// A value only one thread at a time gets at, so a class that keeps its changing state here is
/// `Sendable` and the compiler checks it. It is `Synchronization.Mutex`, which needs a newer iOS
/// and macOS than the app runs on. The lock isn't recursive: don't take it again inside `work`.
public final class Locked<Value: Sendable>: @unchecked Sendable {
    private let lock = UnsafeMutablePointer<pthread_mutex_t>.allocate(capacity: 1)
    private var value: Value

    public init(_ value: Value) {
        self.value = value
        pthread_mutex_init(lock, nil)
    }

    deinit {
        pthread_mutex_destroy(lock)
        lock.deallocate()
    }

    public func withLock<Result: Sendable>(_ work: (inout Value) -> Result) -> Result {
        pthread_mutex_lock(lock)
        defer { pthread_mutex_unlock(lock) }
        return work(&value)
    }
}
#endif
