/// Time for the watch clock and the saved reports, told apart so tests don't wait: `uptime` (which
/// no clock setting moves), `nowMillis` for what is saved, and `sleep` between the watch clock's
/// checks.
public protocol LibraryClock: Sendable {
    func uptime() -> Duration

    func nowMillis() -> Int64

    func sleep(_ time: Duration) async throws
}
