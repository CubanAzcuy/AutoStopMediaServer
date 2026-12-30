import DataLibraryApi
import CoreBasics
import SafeDI

/// The device's own time.
@Instantiable(fulfillingAdditionalTypes: [LibraryClock.self])
public struct SystemLibraryClock: LibraryClock, Instantiable {
    private static let start = ContinuousClock.now

    public init() {}

    public func uptime() -> Duration { ContinuousClock.now - Self.start }

    public func nowMillis() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    public func sleep(_ time: Duration) async throws { try await Task.sleep(for: time) }
}
