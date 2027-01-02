/// Sends a plain-text email to the owner. Who it is, and what signs in to the mail service, the
/// sender is made with.
///
/// The one that sends is `GmailSender` (as in the Kotlin app). It speaks SMTP over a TLS socket,
/// which it needs a connector for.
public protocol EmailSender: Sendable {
    /// Whether there's an address and password to send with.
    var configured: Bool { get }

    /// Throws when the email was not taken.
    func send(subject: String, body: String) async throws
}
