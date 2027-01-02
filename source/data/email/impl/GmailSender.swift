import CoreBasics
import DataEmailApi
import SafeDI

private let gmailHost = "smtp.gmail.com"
/// TLS from the start.
private let gmailPort = 465
/// How much of a refusal is kept.
private let replyKept = 80

/// Sends a plain-text email from the address to itself through Gmail's SMTP server, signed in with
/// an app password. Throws when Gmail says no.
@Instantiable(fulfillingAdditionalTypes: [EmailSender.self])
public struct GmailSender: EmailSender, Instantiable {
    @Received private let emailKeys: EmailKeys
    @Received private let mailConnector: any MailConnector

    /// Whether there's an address and password to send with, and a way to connect.
    public var configured: Bool {
        !isBlank(emailKeys.address) && !isBlank(emailKeys.appPassword) && mailConnector.available
    }

    public init(emailKeys: EmailKeys, mailConnector: any MailConnector) {
        self.emailKeys = emailKeys
        self.mailConnector = mailConnector
    }

    public init(address: String, appPassword: String, connector: any MailConnector) {
        self.init(
            emailKeys: EmailKeys(address: address, appPassword: appPassword),
            mailConnector: connector,
        )
    }

    public func send(subject: String, body: String) async throws {
        guard configured else { throw MailError.notConfigured }
        let connection = try await mailConnector.connect(host: gmailHost, port: gmailPort)
        do {
            try await converse(subject: subject, body: body, on: connection)
        } catch {
            await connection.close()
            throw error
        }
        await connection.close()
    }

    private func converse(subject: String, body: String, on connection: any MailConnection)
        async throws
    {
        let address = emailKeys.address
        let credentials = plainCredentials(address: address, password: emailKeys.appPassword)
        try await step(nil, expecting: 220, on: connection)
        try await step("EHLO hour-glass-tv", expecting: 250, on: connection)
        try await step(
            "AUTH PLAIN \(credentials)",
            expecting: 235,
            on: connection,
            hiding: [credentials, emailKeys.appPassword, withoutSpaces(emailKeys.appPassword)],
        )
        try await step("MAIL FROM:<\(address)>", expecting: 250, on: connection)
        try await step("RCPT TO:<\(address)>", expecting: 250, on: connection)
        try await step("DATA", expecting: 354, on: connection)
        try await step(
            smtpMessage(address: address, subject: subject, body: body),
            expecting: 250,
            on: connection,
        )
        // The email is taken by now: how the goodbye goes doesn't matter.
        try? await step("QUIT", expecting: 221, on: connection)
    }

    /// Sends `line` (unless nil) and reads the reply; throws unless its code is `code`. `secrets`
    /// are cut out of a refusal, should a server say them back.
    private func step(
        _ line: String?,
        expecting code: Int,
        on connection: any MailConnection,
        hiding secrets: [String] = [],
    ) async throws {
        if let line { try await connection.writeLine(line) }
        guard var reply = try await connection.readLine() else { throw MailError.closed }
        // Multi-line replies: "250-…" until "250 …".
        while continues(reply) {
            guard let next = try await connection.readLine() else { break }
            reply = next
        }
        guard reply.hasPrefix(String(code)) else {
            let shown = secrets.reduce(reply) { text, secret in
                text.replacingOccurrences(of: secret, with: "…")
            }
            throw MailError.refused(reply: String(shown.prefix(replyKept)))
        }
    }

    private func continues(_ reply: String) -> Bool {
        reply.utf8.count > 3 && reply.utf8.dropFirst(3).first == UInt8(ascii: "-")
    }

    private func isBlank(_ text: String) -> Bool { text.allSatisfy(\.isWhitespace) }
}

/// Printed or dumped, it shows neither the address nor the password.
extension GmailSender: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String { "GmailSender" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }
}

/// What `AUTH PLAIN` takes: base64 of the address and the password, each after a zero byte. Google
/// shows app passwords with spaces, which aren't part of them.
func plainCredentials(address: String, password: String) -> String {
    base64("\u{0}\(address)\u{0}\(withoutSpaces(password))")
}

/// What follows `DATA`: the headers, the body and the "." that ends it. The connection adds the
/// last CRLF.
func smtpMessage(address: String, subject: String, body: String) -> String {
    let headers = [
        "From: Hour Glass TV <\(address)>",
        "To: <\(address)>",
        "Subject: =?UTF-8?B?\(base64(subject))?=",
        "MIME-Version: 1.0",
        "Content-Type: text/plain; charset=UTF-8",
        "Content-Transfer-Encoding: 8bit",
        "",
    ]
    let lines = body.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        .map(dotStuffed)
    return (headers + lines + ["."]).joined(separator: "\r\n")
}

/// A line that's only "." would end the message: one that starts with a dot gets another.
private func dotStuffed(_ line: String) -> String {
    line.utf8.first == UInt8(ascii: ".") ? ".\(line)" : line
}

private func withoutSpaces(_ password: String) -> String {
    password.replacingOccurrences(of: " ", with: "")
}

private func base64(_ text: String) -> String {
    Data(text.utf8).base64EncodedString()
}
