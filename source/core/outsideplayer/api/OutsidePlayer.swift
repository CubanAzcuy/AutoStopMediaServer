/// What a screen can ask of a playing player that is another program, besides what every video
/// engine answers.
public protocol OutsidePlayer: AnyObject {
    /// Where it shows the video.
    var picture: PlayerPicture { get }
    /// It went away without being asked: the viewer closed its window. State.
    var wentAway: Bool { get }
    /// The length as the player says it, in ms; 0 until it knows. State.
    var durationMs: Int64 { get }
    /// Let go of: the program is being taken down, or is gone.
    var isReleased: Bool { get }
}

/// The players that are other programs, as the app starts them: where the next one shows its video,
/// whether there is one to start at all, and when those let go of are gone.
public protocol OutsidePlayers: AnyObject, Sendable {
    /// Where the next player shows its video.
    var picture: PlayerPicture { get set }
    /// Why nothing can be played here, with what to do about it; nil when the program is there.
    var missing: String? { get }
    /// Waits until every player that was let go of is gone.
    func allClosed() async
}
