import Foundation

@testable import DataEmailImpl

/// A mail server that answers with `replies`, one for each line read, then closes. Keeps every line
/// written to it.
final class FakeMailConnection: MailConnection, @unchecked Sendable {
    private let lock = NSLock()
    private var replies: [String]
    private var lines: [String] = []
    private var closes = 0
    /// Writing a line that starts with this throws.
    private let brokenAt: String?

    init(replies: [String], brokenAt: String? = nil) {
        self.replies = replies
        self.brokenAt = brokenAt
    }

    var written: [String] { lock.withLock { lines } }
    var closed: Int { lock.withLock { closes } }
    var unread: [String] { lock.withLock { replies } }

    func writeLine(_ line: String) async throws {
        if let brokenAt, line.hasPrefix(brokenAt) { throw Broken() }
        lock.withLock { lines.append(line) }
    }

    func readLine() async throws -> String? {
        lock.withLock { replies.isEmpty ? nil : replies.removeFirst() }
    }

    func close() async { lock.withLock { closes += 1 } }

    struct Broken: Error {}
}

/// Hands out its one connection and keeps where it was asked to connect.
final class FakeMailConnector: MailConnector, @unchecked Sendable {
    let available: Bool
    let connection: FakeMailConnection
    private let lock = NSLock()
    private var asked: [String] = []

    init(replies: [String] = [], available: Bool = true, brokenAt: String? = nil) {
        self.available = available
        connection = FakeMailConnection(replies: replies, brokenAt: brokenAt)
    }

    var connections: [String] { lock.withLock { asked } }

    func connect(host: String, port: Int) async throws -> any MailConnection {
        lock.withLock { asked.append("\(host):\(port)") }
        return connection
    }
}
