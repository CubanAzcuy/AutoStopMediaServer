import DataEmailApi
import Foundation
import XCTest

@testable import DataEmailImpl

private let address = "owner@mail.example"
private let password = "abcd efgh ijkl mnop"
/// base64 of "\0owner@mail.example\0abcdefghijklmnop", written out so the test doesn't work it out
/// as the sender does.
private let credentials = "AG93bmVyQG1haWwuZXhhbXBsZQBhYmNkZWZnaGlqa2xtbm9w"
private let accepted = [
    "220 ready", "250 hello", "235 in", "250 from", "250 to", "354 go on", "250 taken", "221 bye",
]

final class GmailSenderTests: XCTestCase {
    private func sender(_ connector: FakeMailConnector) -> GmailSender {
        GmailSender(address: address, appPassword: password, connector: connector)
    }

    private func failure(_ connector: FakeMailConnector) async -> (any Error)? {
        do {
            try await sender(connector).send(subject: "Hello", body: "Body")
            return nil
        } catch {
            return error
        }
    }

    func testTheWholeConversationLineByLine() async throws {
        let connector = FakeMailConnector(replies: accepted)
        try await sender(connector).send(subject: "Hello", body: "One\nTwo")
        XCTAssertEqual(connector.connections, ["smtp.gmail.com:465"])
        let message = """
            From: Hour Glass TV <owner@mail.example>\r\n\
            To: <owner@mail.example>\r\n\
            Subject: =?UTF-8?B?SGVsbG8=?=\r\n\
            MIME-Version: 1.0\r\n\
            Content-Type: text/plain; charset=UTF-8\r\n\
            Content-Transfer-Encoding: 8bit\r\n\
            \r\nOne\r\nTwo\r\n.
            """
        XCTAssertEqual(
            connector.connection.written,
            [
                "EHLO hour-glass-tv",
                "AUTH PLAIN \(credentials)",
                "MAIL FROM:<owner@mail.example>",
                "RCPT TO:<owner@mail.example>",
                "DATA",
                message,
                "QUIT",
            ],
        )
        XCTAssertEqual(connector.connection.unread, [])
        XCTAssertEqual(connector.connection.closed, 1)
    }

    func testRepliesOfSeveralLinesAreReadToTheEnd() async throws {
        var replies = accepted
        replies.replaceSubrange(
            1...1,
            with: ["250-smtp.media.example", "250-SIZE 100", "250 AUTH PLAIN"],
        )
        let connector = FakeMailConnector(replies: replies)
        try await sender(connector).send(subject: "Hello", body: "Body")
        XCTAssertEqual(connector.connection.written.count, 7)
        XCTAssertEqual(connector.connection.unread, [])
    }

    func testARefusedSignInSaysNeitherThePasswordNorTheCredentials() async {
        // A server that says it all back.
        let connector = FakeMailConnector(replies: [
            "220 ready", "250 hello", "535 no: \(credentials) \(password) abcdefghijklmnop",
        ])
        let error = await failure(connector)
        XCTAssertEqual(error as? MailError, .refused(reply: "535 no: … … …"))
        let text = "\(String(describing: error)) \(String(reflecting: error))"
        for secret in [credentials, password, "abcdefghijklmnop"] {
            XCTAssertFalse(text.contains(secret))
        }
        XCTAssertEqual(connector.connection.written.count, 2)
        XCTAssertEqual(connector.connection.closed, 1)
    }

    func testARefusalKeepsOnlyItsStart() async {
        let reply = "554 " + String(repeating: "x", count: 200)
        let error = await failure(FakeMailConnector(replies: [reply]))
        XCTAssertEqual(error as? MailError, .refused(reply: String(reply.prefix(80))))
    }

    func testTheServerClosingPartWayThrowsClosed() async {
        for answered in 0..<7 {
            let connector = FakeMailConnector(replies: Array(accepted.prefix(answered)))
            let error = await failure(connector)
            XCTAssertEqual(error as? MailError, .closed, "after \(answered) replies")
            XCTAssertEqual(connector.connection.closed, 1)
        }
    }

    func testABrokenConnectionIsClosedToo() async {
        let connector = FakeMailConnector(replies: accepted, brokenAt: "MAIL")
        let error = await failure(connector)
        XCTAssertTrue(error is FakeMailConnection.Broken)
        XCTAssertEqual(connector.connection.closed, 1)
    }

    func testAGoodbyeThatGoesWrongDoesNotMatter() async {
        for goodbye in [["421 busy"], []] {
            let connector = FakeMailConnector(replies: Array(accepted.dropLast()) + goodbye)
            let error = await failure(connector)
            XCTAssertNil(error)
            XCTAssertEqual(connector.connection.closed, 1)
        }
    }

    func testAMessageNotTakenThrows() async {
        let connector = FakeMailConnector(replies: Array(accepted.prefix(6)) + ["552 too big"])
        let error = await failure(connector)
        XCTAssertEqual(error as? MailError, .refused(reply: "552 too big"))
        XCTAssertFalse(connector.connection.written.contains("QUIT"))
    }

    func testLinesThatStartWithADotGetAnother() {
        let message = smtpMessage(address: address, subject: "S", body: ".\n..two\na.b\n.\u{301}")
        XCTAssertTrue(message.hasSuffix("\r\n\r\n..\r\n...two\r\na.b\r\n..\u{301}\r\n."))
    }

    func testBothKindsOfLineEndBecomeCrlf() {
        let message = smtpMessage(address: address, subject: "S", body: "one\r\ntwo\nthree\n")
        XCTAssertTrue(message.hasSuffix("\r\n\r\none\r\ntwo\r\nthree\r\n\r\n."))
        XCTAssertFalse(message.contains("\r\r"))
    }

    func testASubjectWithOtherThanAsciiIsEncoded() {
        let message = smtpMessage(address: address, subject: "Bad ending: Amélie", body: "")
        XCTAssertTrue(message.contains("\r\nSubject: =?UTF-8?B?QmFkIGVuZGluZzogQW3DqWxpZQ==?=\r\n"))
    }

    func testSpacesAreNotPartOfAnAppPassword() {
        XCTAssertEqual(plainCredentials(address: address, password: password), credentials)
        XCTAssertEqual(
            plainCredentials(address: address, password: "abcdefghijklmnop"),
            credentials,
        )
    }

    func testConfiguredNeedsAnAddressAPasswordAndAWayToConnect() {
        let open = FakeMailConnector()
        XCTAssertTrue(
            GmailSender(address: address, appPassword: password, connector: open).configured
        )
        XCTAssertFalse(
            GmailSender(address: " ", appPassword: password, connector: open).configured
        )
        XCTAssertFalse(GmailSender(address: address, appPassword: "", connector: open).configured)
        XCTAssertFalse(
            GmailSender(
                address: address,
                appPassword: password,
                connector: FakeMailConnector(available: false),
            )
            .configured
        )
        XCTAssertFalse(
            GmailSender(address: address, appPassword: password, connector: NoMailConnector())
                .configured
        )
    }

    func testWhatIsNotConfiguredDoesNotConnect() async {
        let connector = FakeMailConnector(available: false)
        let error = await failure(connector)
        XCTAssertEqual(error as? MailError, .notConfigured)
        XCTAssertEqual(connector.connections, [])
    }

    func testPrintingShowsNeitherAddressNorPassword() {
        let gmail = sender(FakeMailConnector())
        let keys = EmailKeys(address: address, appPassword: password)
        var text = "\(gmail) \(String(reflecting: gmail)) \(keys) \(String(reflecting: keys))"
        dump(gmail, to: &text)
        dump(keys, to: &text)
        XCTAssertFalse(text.contains(address))
        XCTAssertFalse(text.contains(password))
    }
}
