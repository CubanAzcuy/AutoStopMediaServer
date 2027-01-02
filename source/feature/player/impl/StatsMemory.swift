/// Whether the stats panel was left open: kept for as long as the app runs, not saved. Main thread
/// only.
public final class StatsMemory: @unchecked Sendable {
    public static let visit = StatsMemory()
    public var open = false

    public init() {}
}
