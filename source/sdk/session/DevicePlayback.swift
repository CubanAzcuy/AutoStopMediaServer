import SdkJellyfin

/// What this device plays, told to the servers: the app reads it for the platform it runs on. Asked for on every playback, because where
/// the sound goes and what the screen shows change.
public struct DevicePlayback: Sendable {
    public var capabilities: @Sendable () async -> JellyfinCapabilities

    public init(capabilities: @escaping @Sendable () async -> JellyfinCapabilities = { .basic }) {
        self.capabilities = capabilities
    }
}
