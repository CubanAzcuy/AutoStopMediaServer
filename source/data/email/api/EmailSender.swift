/// Sends a plain-text email to the owner. Who it is, and what signs in to the mail service, the sender is made with.
///
/// The Kotlin app's `GmailSender` speaks SMTP over a TLS socket, which there is no way to do here on every platform yet, so there is no sender
/// that really sends (`NoEmailSender`).
public protocol EmailSender: Sendable {
    /// Whether there's an address and password to send with.
    var configured: Bool { get }

    /// Throws when the email was not taken.
    func send(subject: String, body: String) async throws
}
