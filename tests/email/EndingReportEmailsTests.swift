import CoreStorageApi
import CoreStorageImpl
import DataEmailApi
import Foundation
import SdkApi
import XCTest

@testable import DataEmailImpl

private let den = "http://den.media.example"

/// Keeps what it was asked to send; `failing` makes the subjects in it throw.
private final class FakeEmailSender: EmailSender, @unchecked Sendable {
    let configured: Bool
    private let lock = NSLock()
    private var taken: [(subject: String, body: String)] = []
    private var refused: Set<String> = []
    private var tried = 0

    init(configured: Bool = true) { self.configured = configured }

    var sent: [(subject: String, body: String)] { lock.withLock { taken } }
    var attempts: Int { lock.withLock { tried } }
    var failing: Set<String> {
        get { lock.withLock { refused } }
        set { lock.withLock { refused = newValue } }
    }

    func send(subject: String, body: String) async throws {
        lock.withLock { tried += 1 }
        // Long enough for another send to overlap, if they weren't one at a time.
        try await Task.sleep(for: .milliseconds(20))
        if failing.contains(subject) { throw Refused() }
        lock.withLock { taken.append((subject, body)) }
    }

    private struct Refused: Error {}
}

final class EndingReportEmailsTests: XCTestCase {
    private var servers: SqlServerStore!
    private var reports: SqlEndingReportStore!

    override func setUp() async throws {
        let database = try StorageDatabase.inMemory()
        servers = SqlServerStore(storageDatabase: database)
        reports = SqlEndingReportStore(storageDatabase: database)
        try await servers.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
    }

    private func emails(_ sender: any EmailSender) -> DefaultEndingReportEmails {
        DefaultEndingReportEmails(
            endingReportStore: reports,
            serverStore: servers,
            emailSender: sender,
            now: { 5_000 },
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: TimeZone(identifier: "UTC")!,
        )
    }

    private func report(_ title: String, at millis: Int64) async throws {
        try await reports.save(
            StoredEndingReport(
                baseUrl: den,
                accountId: "u1",
                accountName: "Sam",
                itemId: title.lowercased(),
                title: title,
                filePath: nil,
                positionMs: 1_000,
                runtimeMs: 2_000,
                reportedAtMillis: millis,
            )
        )
    }

    private func unsentTitles() async throws -> [String] { try await reports.unsent().map(\.title) }

    func testEveryUnsentReportGoesOldestFirst() async throws {
        try await report("Two", at: 2_000)
        try await report("One", at: 1_000)
        let sender = FakeEmailSender()
        let emails = emails(sender)
        emails.sendUnsent()
        await emails.finished()
        XCTAssertEqual(sender.sent.map(\.subject), ["Bad ending: One", "Bad ending: Two"])
        XCTAssertTrue(sender.sent[0].body.contains("When: Thu 1 Jan 1970, 00:00"))
        XCTAssertTrue(sender.sent[0].body.contains("Open it: \(den)/web/#/details?id=one"))
        let left = try await unsentTitles()
        XCTAssertEqual(left, [])
    }

    func testAskingAgainWhileSendingDoesNotSendTwice() async throws {
        try await report("One", at: 1_000)
        let sender = FakeEmailSender()
        let emails = emails(sender)
        emails.sendUnsent()
        emails.sendUnsent()
        emails.sendUnsent()
        await emails.finished()
        XCTAssertEqual(sender.attempts, 1)
    }

    func testAFailureStopsThereAndTheRestGoNextTime() async throws {
        try await report("One", at: 1_000)
        try await report("Two", at: 2_000)
        try await report("Three", at: 3_000)
        let sender = FakeEmailSender()
        sender.failing = ["Bad ending: Two"]
        let emails = emails(sender)
        emails.sendUnsent()
        await emails.finished()
        XCTAssertEqual(sender.sent.map(\.subject), ["Bad ending: One"])
        XCTAssertEqual(sender.attempts, 2)
        let kept = try await unsentTitles()
        XCTAssertEqual(kept, ["Two", "Three"])

        sender.failing = []
        emails.sendUnsent()
        await emails.finished()
        XCTAssertEqual(
            sender.sent.map(\.subject),
            ["Bad ending: One", "Bad ending: Two", "Bad ending: Three"],
        )
        let left = try await unsentTitles()
        XCTAssertEqual(left, [])
    }

    func testWithoutAnAddressNothingIsSentAndTheReportStays() async throws {
        try await report("One", at: 1_000)
        let sender = FakeEmailSender(configured: false)
        let emails = emails(sender)
        emails.sendUnsent()
        await emails.finished()
        XCTAssertEqual(sender.attempts, 0)
        let kept = try await unsentTitles()
        XCTAssertEqual(kept, ["One"])
    }

    func testTheBuildWithNoSenderKeepsTheReport() async throws {
        try await report("One", at: 1_000)
        let emails = emails(
            GmailSender(
                address: "owner@mail.example",
                appPassword: "abcd efgh ijkl mnop",
                connector: NoMailConnector(),
            )
        )
        emails.sendUnsent()
        await emails.finished()
        let kept = try await unsentTitles()
        XCTAssertEqual(kept, ["One"])
    }
}
