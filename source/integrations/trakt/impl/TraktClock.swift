import CoreBasics

/// The time `DefaultTrakt` goes by; tests move their own.
public protocol TraktClock: Sendable {
    /// The wall clock, for when a token runs out (which is saved).
    func currentTimeMillis() -> Int64

    /// Time that only goes forward, for how old what's cached is.
    func elapsed() -> Duration

    /// Waits; throws `CancellationError` when the task is cancelled.
    func sleep(for duration: Duration) async throws
}

public struct SystemTraktClock: TraktClock {
    private static let start = ContinuousClock.now

    public init() {}

    public func currentTimeMillis() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    public func elapsed() -> Duration { ContinuousClock.now - Self.start }

    public func sleep(for duration: Duration) async throws { try await Task.sleep(for: duration) }
}
