import CoreBasics
import SafeDI

/// Time, told apart so tests don't wait: `nowMillis` for what is saved, `uptime` (which no clock
/// setting moves) for lockouts.
public protocol AccountClock: Sendable {
    func nowMillis() -> Int64

    func uptime() -> Duration
}

@Instantiable(fulfillingAdditionalTypes: [AccountClock.self])
public struct SystemAccountClock: AccountClock, Instantiable {
    private static let start = ContinuousClock.now

    public init() {}

    public func nowMillis() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    public func uptime() -> Duration { ContinuousClock.now - Self.start }
}
