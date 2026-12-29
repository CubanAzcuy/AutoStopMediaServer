/// Why an email wasn't taken. None of them holds the password or the line that signs in.
public enum MailError: Error, Equatable, Sendable {
    /// The server closed the connection before the conversation was over.
    case closed
    /// The server answered something else than it should have; the start of what it said.
    case refused(reply: String)
    /// There's no address, password or way to connect.
    case notConfigured
}
