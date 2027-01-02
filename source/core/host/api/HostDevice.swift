/// What this computer is, for the servers' lists of devices. Kinds, never the owner's own name for
/// theirs.
public protocol HostDevice: Sendable {
    /// "macOS", "Linux", "Windows".
    var systemName: String { get }
    /// "Terminal on a Mac".
    var deviceName: String { get }
}
