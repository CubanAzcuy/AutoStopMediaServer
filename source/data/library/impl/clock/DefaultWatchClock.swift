import DataLibraryApi
import CoreBasics
import SdkApi
import SdkSession

/// `WatchClock` for the session: counts time while playing (from the player's reports), and checks every `checkEvery` whether the time's up (and
/// nothing's playing) or it's been idle too long. Its checks stop once this session isn't the signed-in one.
final class DefaultWatchClock: WatchClock, @unchecked Sendable {
    /// What's been counted so far.
    private struct Progress {
        /// The exact time left (the session shows it in whole minutes); nil: not timed.
        var timeLeft: Duration?
        var lastPick: Duration
        var used = Duration.zero
        /// When the last report came while playing (nil: not playing, or paused).
        var playingSince: Duration?
        /// A title is open in the player (playing or paused): it's let finish, and isn't idle.
        var inTitle = false
    }

    private static let checkEvery = Duration.seconds(15)

    /// A gap between reports longer than this isn't counted (paused in the background, a crash).
    private static let longestGap = Duration.seconds(60)

    /// The session this clock is for.
    private weak var graph: SessionGraph?
    private let signInManager: any SignInManager
    private let libraryClock: any LibraryClock
    private let allowance: Duration?
    private let state: StateHolder<WatchSession>
    private let lock = NSLock()
    private var progress: Progress

    init(graph: SessionGraph, signInManager: any SignInManager, libraryClock: any LibraryClock) {
        self.graph = graph
        self.signInManager = signInManager
        self.libraryClock = libraryClock
        allowance = graph.active.timeAllowance
        state = StateHolder(.unlimited)
        progress = Progress(timeLeft: allowance, lastPick: libraryClock.uptime())
        guard let allowance else { return }
        state.value = activeWith(allowance)
        graph.sessionScope.launch { [weak self, libraryClock] in
            repeat {
                do { try await libraryClock.sleep(DefaultWatchClock.checkEvery) } catch { return }
            } while self?.check() == true
        }
    }

    var session: WatchSession { state.value }

    func observeSession() -> AsyncStream<WatchSession> { state.values }

    func fits(_ length: Duration) -> Bool {
        lock.withLock { progress.timeLeft }.map { TimeGrace.fits(length, $0) } ?? true
    }

    /// Once the time's up, picking no longer puts off the idle sign-out.
    func picked() {
        if case .ended = state.value { return }
        let now = libraryClock.uptime()
        lock.withLock { progress.lastPick = now }
    }

    func nothingFits() { endWith(.nothingFits) }

    func stopped() {
        if allowance == nil { return }
        let timeLeft = lock.withLock {
            progress.inTitle = false
            progress.playingSince = nil
            return progress.timeLeft
        }
        if timeLeft == .zero { endWith(.noTimeLeft) }
    }

    func end(why: String) {
        if allowance == nil || !isCurrent { return }
        Task { [signInManager] in await signInManager.signOut(notice: why) }
    }

    /// Counts the time since the last report while playing; a stop ends the counting (and, out of time, the session).
    func played(_ report: PlaybackReport) {
        guard let allowance else { return }
        let now = libraryClock.uptime()
        let (left, inTitle) = lock.withLock {
            count(report, now: now, allowance: allowance)
            return (progress.timeLeft, progress.inTitle)
        }
        guard let left else { return }
        state.update { current in
            if case .active = current { current = activeWith(left) }
        }
        if !inTitle && left == .zero { endWith(.noTimeLeft) }
    }

    /// One of the checks made every `checkEvery`. False when no more are needed.
    @discardableResult
    func check() -> Bool {
        if !isCurrent { return false }
        let counted = lock.withLock { progress }
        if counted.inTitle { return true }
        // Before the time check: an ended session nobody presses OK on is signed out too.
        if libraryClock.uptime() - counted.lastPick >= watchIdleLimit {
            end(why: "Signed out after \(watchIdleLimit.components.seconds / 60) minutes without picking anything")
            return false
        }
        if counted.timeLeft == .zero { endWith(.noTimeLeft) }
        return true
    }

    /// Where the counting stands after `report`, which came at `now`. With the lock held.
    private func count(_ report: PlaybackReport, now: Duration, allowance: Duration) {
        let gap = progress.playingSince.map { now - $0 }
        if let gap, gap <= Self.longestGap { progress.used += gap }
        let inTitle = report.event != .stopped
        progress.timeLeft = max(allowance - progress.used, .zero)
        progress.lastPick = now
        progress.playingSince = inTitle && !report.paused ? now : nil
        progress.inTitle = inTitle
    }

    /// The time's up: the session turns Ended (once; the first reason stays).
    private func endWith(_ reason: EndReason) {
        if allowance == nil || !isCurrent { return }
        state.update { current in
            if case .active = current { current = .ended(reason) }
        }
    }

    /// Active with `left` in whole minutes, rounded up: it reads 0 only when nothing's left.
    private func activeWith(_ left: Duration) -> WatchSession {
        .active(minutesLeft: Int((left.wholeMilliseconds + 59_999) / 60_000))
    }

    private var isCurrent: Bool { graph != nil && signInManager.signedIn === graph }
}
