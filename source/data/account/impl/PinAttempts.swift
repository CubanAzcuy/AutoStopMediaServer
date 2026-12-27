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

/// Slows down guessing PINs: after `tries` wrong ones in a row an account takes none for `firstWait`, twice as long after each `tries` more, up to
/// `longestWait`. A right PIN starts over. Kept in memory, one for the whole app.
@Instantiable
public final class PinAttempts: Instantiable, Sendable {
    private static let tries = 5
    private static let firstWait = Duration.seconds(30)
    private static let longestWait = Duration.seconds(15 * 60)

    /// Doubling stops here (well past `longestWait`), so the factor can't overflow.
    private static let mostDoublings = 10

    /// An account's wrong tries in a row, and until when (in `AccountClock.uptime`) it takes no more.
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
                failures[account] = Failures(count: count, lockedUntil: wait.map { accountClock.uptime() + $0 })
                outcome = wait.map { PinAttempt.locked(wait: $0) } ?? .wrong
            }
        }
        return outcome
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
