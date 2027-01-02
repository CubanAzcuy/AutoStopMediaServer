import SdkApi

/// "This one ends wrong" from the player (a manually cut episode that stops early or runs on):
/// saved with who reported it, the title (an episode with its show's name), and where it was.
public protocol EndingReports: Sendable {
    /// Reports `item`'s ending, seen at `positionMs`, then runs `onSaved`. Saved in its own task,
    /// not the screen's: asked, it finishes even if the screen goes. `onSaved` doesn't run when it
    /// couldn't be saved.
    func report(item: MediaItem, positionMs: Int64, onSaved: @escaping @Sendable () -> Void)
}
