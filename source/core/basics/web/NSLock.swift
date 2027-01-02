/// A web page has one thread, so there is nothing to keep apart. Foundation's name, for the code
/// that is shared with the other platforms.
public final class NSLock: @unchecked Sendable {
    public init() {}
    public func lock() {}
    public func unlock() {}
    public func withLock<Result>(_ body: () throws -> Result) rethrows -> Result { try body() }
}
