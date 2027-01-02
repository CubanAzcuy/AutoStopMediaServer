/// A timed sub account's time: what's left of the time picked at sign-in. Only watching uses it
/// (browsing is free), but `idleLimit` without picking anything ends the session too. When the
/// time's up, the title playing finishes, then `session` turns `.ended`; with no OK on "Time's up"
/// for `idleLimit`, the session is signed out anyway. For every other account `session` stays
/// `.unlimited`.
public protocol WatchClock: Sendable {
    /// Active (with the minutes left) or Ended (and why).
    var session: WatchSession { get }

    /// `session` now, then each change: the one stream pages observe.
    func observeSession() -> AsyncStream<WatchSession>

    /// Whether `length` (what's left of a title) fits in the time left, with a little grace (1 h 39
    /// m fits 1 h 30 m); always true when not timed.
    func fits(_ length: Duration) -> Bool

    /// Something was picked (a page opened, a title played): the idle clock starts again.
    func picked()

    /// Home found nothing short enough for the time left: `session` turns Ended
    /// (`EndReason.nothingFits`). Only Home can tell, since the clock doesn't know the library.
    func nothingFits()

    /// Nothing is playing any more (the player went away without a final report): clears that a
    /// title is open and playing, without adding time, so a lost stopped report can't leave the
    /// clock stuck "in a title".
    func stopped()

    /// Ends a timed session now, saying `why` (leaving, idle, OK on "Time's up").
    func end(why: String)
}

/// On Home this long without picking anything: signed out.
public let watchIdleLimit: Duration = .seconds(15 * 60)
