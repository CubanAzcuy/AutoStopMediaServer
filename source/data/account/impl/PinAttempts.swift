import CoreStorageApi
import SafeDI
import SdkApi

/// How a try at a PIN went.
public enum PinAttempt: Equatable, Sendable {
    case right

    case wrong

    /// No PIN is taken for `wait`.
    case locked(wait: Duration)
}

/// An account's wrong tries in a row, as a platform that keeps them over a restart saves them.
/// `lockedFor`: how long it still takes no PIN, counted from when this was made.
public struct PinFailures: Equatable, Sendable {
    public var account: AccountKey
    public var count: Int
    public var lockedFor: Duration?

    public init(account: AccountKey, count: Int, lockedFor: Duration? = nil) {
        self.account = account
        self.count = count
        self.lockedFor = lockedFor
    }
}

/// Slows down guessing PINs: after `tries` wrong ones in a row an account takes none for
/// `firstWait`, twice as long after each `tries` more, up to `longestWait`. A right PIN starts
/// over. Kept in memory, one for the whole app; a platform whose app is stopped and started at will
/// (the terminal's command) saves them itself (`saved`, `restore`).
@Instantiable
public final class PinAttempts: Instantiable, Sendable {
    private static let tries = 5
    private static let firstWait = Duration.seconds(30)
    private static let longestWait = Duration.seconds(15 * 60)

    /// Doubling stops here (well past `longestWait`), so the factor can't overflow.
    private static let mostDoublings = 10

    /// A restored count is no higher than this: by then every wait is `longestWait`, and a count
    /// from a file can be any number.
    private static let mostRestored = tries * (mostDoublings + 1)

    /// An account's wrong tries in a row, and until when (in `AccountClock.uptime`) it takes no
    /// more.
    private struct Failures: Equatable, Sendable {
        var count: Int
        var lockedUntil: Duration?
    }

    @Received let accountClock: any AccountClock

    private let failures = StateHolder<[AccountKey: Failures]>([:])

    public init(accountClock: any AccountClock) {
        self.accountClock = accountClock
    }

    /// How long `account` takes no PIN; nil: it takes one now.
    public func lockedFor(_ account: AccountKey) -> Duration? { timeLeft(failures.value[account]) }

    /// One try for `account`: `matches` is only asked when it isn't locked. One try at a time.
    public func attempt(_ account: AccountKey, matches: () -> Bool) -> PinAttempt {
        var outcome = PinAttempt.wrong
        failures.update { failures in
            if let wait = timeLeft(failures[account]) {
                outcome = .locked(wait: wait)
            } else if matches() {
                failures[account] = nil
                outcome = .right
            } else {
                let count = (failures[account]?.count ?? 0) + 1
                let wait = waitAfter(count)
                failures[account] = Failures(
                    count: count,
                    lockedUntil: wait.map { accountClock.uptime() + $0 },
                )
                outcome = wait.map { PinAttempt.locked(wait: $0) } ?? .wrong
            }
        }
        return outcome
    }

    /// Every account's wrong tries in a row as they stand now, for a platform that keeps them over
    /// a restart.
    public func saved() -> [PinFailures] {
        failures.value.map {
            PinFailures(account: $0.key, count: $0.value.count, lockedFor: timeLeft($0.value))
        }
    }

    /// Puts back what `saved` gave before the app was stopped: the counts go on from there, and a
    /// wait that was not over is waited out (never longer than `longestWait`, whatever was saved).
    public func restore(_ saved: [PinFailures]) {
        let now = accountClock.uptime()
        failures.update { failures in
            // swiftlint:disable:next empty_count - a number, not a collection
            for entry in saved where entry.count > 0 {
                let wait = entry.lockedFor.map { min($0, Self.longestWait) }
                let lockedUntil: Duration? = wait.flatMap { $0 > .zero ? now + $0 : nil }
                failures[entry.account] = Failures(
                    count: min(entry.count, Self.mostRestored),
                    lockedUntil: lockedUntil,
                )
            }
        }
    }

    private func timeLeft(_ failures: Failures?) -> Duration? {
        guard let until = failures?.lockedUntil else { return nil }
        let left = until - accountClock.uptime()
        return left > .zero ? left : nil
    }

    /// The wait the `count`th wrong try in a row brings; nil: none.
    private func waitAfter(_ count: Int) -> Duration? {
        if count % Self.tries != 0 { return nil }
        let doublings = min(count / Self.tries - 1, Self.mostDoublings)
        return min(Self.firstWait * (1 << doublings), Self.longestWait)
    }
}
