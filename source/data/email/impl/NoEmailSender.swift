import DataEmailApi
import SafeDI

/// The `EmailSender` of a build that can't send: nothing is sent, and the reports stay saved.
@Instantiable(fulfillingAdditionalTypes: [EmailSender.self])
public struct NoEmailSender: EmailSender, Instantiable {
    public var configured: Bool { false }

    public init() {}

    public func send(subject: String, body: String) async throws {
        throw NoEmailSenderError()
    }
}

struct NoEmailSenderError: Error {}
