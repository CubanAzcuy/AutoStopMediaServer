/// Lines of text to a started player and back, over whatever this system has for it (a socket in a
/// folder, a named pipe).
public protocol PlayerChannel: AnyObject, Sendable {
    /// One line; the line break is added. After `close`, or when the player is gone, it does
    /// nothing.
    func send(_ line: String)
    /// Every line the player writes, in order. It finishes when the player closes its end or after
    /// `close`. To be read by one reader.
    var lines: AsyncStream<String> { get }
    func close()
}

/// Where a player listens: `address` is what the player is told to open; `folder` is made for it
/// alone, private to this user, or nil where the system needs none.
public struct ChannelPlace: Hashable, Sendable {
    public var address: String
    public var folder: String?

    public init(address: String, folder: String?) {
        self.address = address
        self.folder = folder
    }
}

public struct ChannelNotOpen: Error, Equatable {
    public init() {}
}

/// Makes the place for a player to listen at, and opens the channel to a player that does.
public protocol PlayerChannels: Sendable {
    /// A new place nobody else can read or guess.
    func makePlace() throws -> ChannelPlace
    /// Throws `ChannelNotOpen` while the player isn't listening there yet: ask again in a moment.
    func open(_ place: ChannelPlace) throws -> any PlayerChannel
    /// Takes away what `makePlace` made.
    func remove(_ place: ChannelPlace)
}
