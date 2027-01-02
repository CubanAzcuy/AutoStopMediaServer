/// The `MailConnector` of a build that can't open a connection to a mail server: nothing is sent,
/// and the reports stay saved. The app uses `SecureMailConnector`.
public struct NoMailConnector: MailConnector {
    public var available: Bool { false }

    public init() {}

    public func connect(host: String, port: Int) async throws -> any MailConnection {
        throw MailError.notConfigured
    }
}
