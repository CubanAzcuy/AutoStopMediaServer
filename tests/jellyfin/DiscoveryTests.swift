import Foundation
import SdkApi
import SdkJellyfin
import XCTest

final class DiscoveryTests: XCTestCase {
    private let home =
        #"{"Address":"http://192.168.1.20:8096","Id":"abc","Name":"Home","EndpointAddress":null}"#

    func testAServerThatAnswersIsFound() async {
        let found = await discovered([home])
        XCTAssertEqual(
            found,
            [DiscoveredServer(id: "abc", name: "Home", address: "http://192.168.1.20:8096")],
        )
    }

    func testAServerThatAnswersTwiceIsFoundOnceAsItFirstAnswered() async {
        let found = await discovered([
            home, answer(address: "http://10.0.0.20:8096", id: "abc", name: "Other"),
            answer(address: "http://192.168.1.30:8096", id: "def", name: "Attic"),
        ])
        XCTAssertEqual(found.map(\.id), ["abc", "def"])
        XCTAssertEqual(found.first?.address, "http://192.168.1.20:8096")
    }

    func testAnAnswerThatIsNoServersIsPassedOver() async {
        let broken = [
            "", "hello", "{", "[]", "null", "7", #"{"Name":"No address"}"#,
            #"{"Address":"http://media.example"}"#,
            #"{"Address":7,"Id":"x"}"#, #"{"Address":"http://media.example","Id":["x"]}"#,
            #"{"Address":"http://media.example","Id":""}"#, #"{"Address":"","Id":"x"}"#,
            answer(address: "http://media.example", id: String(repeating: "x", count: 129)),
            #"{"Address":"http://media.example","Id":"a\u0000b"}"#,
        ]
        let found = await discovered(broken + [home])
        XCTAssertEqual(found.map(\.id), ["abc"])
    }

    func testAnAddressThatIsNotHttpOrHttpsIsDropped() async {
        let addresses = [
            "ftp://media.example", "file:///etc/hosts", "javascript:alert(1)", "media.example:8096",
            "192.168.1.20",
            "//media.example", "http://", "https:///path", "http://user:secret@media.example",
            "http://user@media.example",
            "http://media.example/?next=1", "http://media.example/#part",
            "http://media.example:70000",
            "http://media .example", "http://media.example\\n",
            "http://media.example/" + String(repeating: "a", count: 300),
        ]
        let found = await discovered(
            addresses.enumerated().map { answer(address: $0.element, id: "server\($0.offset)") }
        )
        XCTAssertEqual(found.map(\.address), [])
    }

    func testHttpsAPortAPathAndAnIpv6HostAreKept() async {
        let addresses = [
            "https://media.example", "HTTP://media.example:8096", "http://media.example/jellyfin",
            "http://[fe80::1]:8096",
        ]
        let found = await discovered(
            addresses.enumerated().map { answer(address: $0.element, id: "server\($0.offset)") }
        )
        XCTAssertEqual(found.map(\.address), addresses)
    }

    func testAServerWithoutANameIsCalledJellyfin() async {
        let found = await discovered([
            #"{"Address":"http://media.example","Id":"abc"}"#, answer(id: "def", name: "  "),
        ])
        XCTAssertEqual(found.map(\.name), ["Jellyfin", "Jellyfin"])
    }

    func testANameIsKeptToOneShortLine() async {
        let found = await discovered([
            answer(id: "abc", name: #"Ho\nme\u202e"#),
            answer(id: "def", name: String(repeating: "n", count: 500)),
        ])
        XCTAssertEqual(found.map(\.name), ["Home", String(repeating: "n", count: 64)])
    }

    func testAnAnswerTooLongIsNotRead() async {
        let padded =
            #"{"Address":"http://media.example","Id":"big","Name":""#
            + String(repeating: "n", count: 5_000) + #""}"#
        let found = await discovered([padded, home])
        XCTAssertEqual(found.map(\.id), ["abc"])
    }

    func testOnlySoManyServersAreTaken() async {
        let found = await discovered((0..<100).map { answer(id: "server\($0)") })
        XCTAssertEqual(found.count, 32)
    }

    func testOnlySoManyAnswersAreRead() async {
        let found = await discovered(Array(repeating: "junk", count: 256) + [home])
        XCTAssertEqual(found, [])
    }

    func testNobodyAnsweringUntilTheWindowEndsGivesNothing() async {
        let found = await servers(found: SilentFinder(), window: .milliseconds(50))
        XCTAssertEqual(found, [])
    }

    func testTheSearchIsGivenItsWindow() async {
        let finder = FakeFinder(answers: [])
        _ = await servers(found: finder, window: .seconds(7))
        XCTAssertEqual(finder.windows, [.seconds(7)])
    }

    private func discovered(_ answers: [String]) async -> [DiscoveredServer] {
        await servers(found: FakeFinder(answers: answers), window: .seconds(30))
    }

    private func servers(found finder: any ServerFinder, window: Duration) async
        -> [DiscoveredServer]
    {
        var found: [DiscoveredServer] = []
        for await result in JellyfinServerApi(client: client(server([:])), finder: finder)
            .discover(window: window)
        {
            if case .content(let server) = result { found.append(server) }
        }
        return found
    }

    private func answer(
        address: String = "http://media.example:8096",
        id: String,
        name: String = "Home",
    ) -> String {
        #"{"Address":"\#(address)","Id":"\#(id)","Name":"\#(name)"}"#
    }
}

// Shared across threads: `lock` guards `asked`.
private final class FakeFinder: ServerFinder, @unchecked Sendable {
    private let replies: [String]
    private let lock = NSLock()
    private var asked: [Duration] = []

    init(answers: [String]) {
        replies = answers
    }

    var windows: [Duration] { lock.withLock { asked } }

    func answers(within window: Duration) -> AsyncStream<[UInt8]> {
        lock.withLock { asked.append(window) }
        return AsyncStream { continuation in
            for reply in replies { continuation.yield(Array(reply.utf8)) }
            continuation.finish()
        }
    }
}

/// Nobody answers, and it never ends by itself.
private struct SilentFinder: ServerFinder {
    func answers(within window: Duration) -> AsyncStream<[UInt8]> {
        AsyncStream { _ in }
    }
}
