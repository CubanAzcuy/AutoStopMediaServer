/// One open connection to a mail server, a line at a time. TLS from the start, with the server's certificate and name checked: the password
/// goes over it.
public protocol MailConnection: Sendable {
    /// Sends `line`; the connection adds the CRLF.
    func writeLine(_ line: String) async throws
    /// The server's next line without its CRLF; nil when the server closed the connection.
    func readLine() async throws -> String?
    func close() async
}

/// Opens connections to mail servers.
public protocol MailConnector: Sendable {
    /// False when this build has no way to open one.
    var available: Bool { get }
    func connect(host: String, port: Int) async throws -> any MailConnection
}
