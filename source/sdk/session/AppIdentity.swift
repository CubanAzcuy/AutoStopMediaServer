/// Who this app is to the servers, told by the app for the platform it runs on.
public struct AppIdentity: Equatable, Sendable {
    /// As a server's dashboard shows the app.
    public var name: String
    public var version: String
    /// The system it runs on, as Plex shows it ("Android TV", "iOS", "Linux").
    public var platform: String
    /// This device's model or name ("Google TV Streamer"), as a server's dashboard shows it.
    public var deviceName: String

    public init(name: String = "Hour Glass", version: String, platform: String, deviceName: String)
    {
        self.name = name
        self.version = version
        self.platform = platform
        self.deviceName = deviceName
    }
}
