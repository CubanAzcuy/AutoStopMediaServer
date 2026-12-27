/// This TV's saved device id: one row. Not async: it's read once, when the first server client is made (a tiny read). Making the id is
/// sdk/session's (DeviceIdentity).
public protocol DeviceStore: Sendable {
    func deviceId() throws -> String?

    /// Saves `id` unless one is already saved (the first one stays).
    func saveDeviceId(_ id: String) throws
}
