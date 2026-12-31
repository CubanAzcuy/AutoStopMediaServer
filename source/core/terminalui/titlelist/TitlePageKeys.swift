/// What the page beside the list tells the list's keys: how to play it, and whether it is a show with episodes to open. Enter is typed
/// in the find box, so the box has to know.
public final class TitlePageKeys {
    public var play: () -> Void = {}
    public var hasEpisodes = false

    public init() {}
}
