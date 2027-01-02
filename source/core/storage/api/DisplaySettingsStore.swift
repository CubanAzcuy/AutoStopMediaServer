/// How this TV draws things, picked in Settings: plain codes, one row.
public protocol DisplaySettingsStore: Sendable {
    /// The loading board's look code ("flip", "led"), or nil when never picked; the current one,
    /// then each change.
    var loadingStyle: AsyncStream<String?> { get }

    func setLoadingStyle(_ code: String) async throws
}
