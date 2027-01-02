import FeaturePlayerApi
import SdkApi
import XCTest

@testable import FeaturePlayerImpl

/// What the stats panel does differently by platform, as far as a Mac can tell.
final class StatsPlatformTests: XCTestCase {
    private func copier(_ platform: String) throws -> String {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        return try String(
            contentsOf: repo.appendingPathComponent(
                "source/feature/player/impl/ui/\(platform)/PlatformTextCopier.swift"
            ),
            encoding: .utf8,
        )
    }

    /// The copiers are in the platform folders, which only their own platform compiles: their
    /// sources are read.
    func testOnlyDesktopsCopy() throws {
        let none = "func platformTextCopier() -> (any TextCopier)? { nil }"
        XCTAssertTrue(try copier("android").contains(none))
        XCTAssertFalse(try copier("linux").contains(none))
        XCTAssertFalse(try copier("web").contains(none))
        let apple = try copier("apple").components(separatedBy: "#else")
        XCTAssertEqual(apple.count, 2)
        XCTAssertTrue(apple[0].contains("#if targetEnvironment(macCatalyst) || os(macOS)"))
        XCTAssertTrue(apple[0].contains("MacTextCopier"))
        XCTAssertTrue(apple[1].contains(none))
    }

    func testAShortRoomKeepsWhatMattersMostInItsOrder() {
        let lines = [
            "Playing: Direct", "Buffer: 5.0 s ahead", "▁▂▃", "Connection: 40.0 Mbps arriving",
            "Pauses: 2, 3.0 s in all",
            "  at 0:01:00: 1.0 s, 0.0 s ahead before, data",
            "  at 0:02:00: 2.0 s, 0.0 s ahead before, data",
            "Frames: 0 dropped, 0 in the last 10 s",
            "Tried again after an error",
        ]
        XCTAssertEqual(statsThatFit(lines, rows: 100, columns: 80), lines)
        XCTAssertEqual(
            statsThatFit(lines, rows: 3, columns: 80),
            ["Playing: Direct", "Buffer: 5.0 s ahead", "Pauses: 2, 3.0 s in all"],
        )
        // Of the pauses the newest.
        XCTAssertEqual(
            statsThatFit(lines, rows: 6, columns: 80),
            [
                "Playing: Direct", "Buffer: 5.0 s ahead", "Connection: 40.0 Mbps arriving",
                "Pauses: 2, 3.0 s in all",
                "  at 0:02:00: 2.0 s, 0.0 s ahead before, data",
                "Frames: 0 dropped, 0 in the last 10 s",
            ],
        )
        XCTAssertEqual(statsThatFit(lines, rows: 0, columns: 80), [])
    }

    func testALongLineTakesTheRowsItWrapsTo() {
        XCTAssertEqual(
            statsThatFit(["Playing: Direct", "Buffer: 5.0 s ahead"], rows: 2, columns: 16),
            ["Playing: Direct"],
        )
    }

    func testAPlayerThatDoesNotSayLeavesTheLineOut() {
        var stats = StreamStats()
        stats.decoder = "c2.android.hevc.decoder, hardware"
        stats.droppedFrames = 3
        stats.loadMs = 200
        let facts = StatsFacts(stream: PlaybackStream(method: .directPlay, format: .file, url: ""))
        let lines = statsLines(facts, stats: stats, history: StatsHistory(), screen: nil)
        XCTAssertTrue(lines.contains("Decoder: c2.android.hevc.decoder, hardware"))
        XCTAssertTrue(lines.contains("Frames: 3 dropped, 0 in the last 10 s"))
        XCTAssertTrue(lines.contains("Last segment: 200 ms loading"))
        XCTAssertFalse(lines.contains { $0.hasPrefix("Buffer") })
        stats.decoder = "http://media.example/x"
        XCTAssertFalse(
            statsLines(facts, stats: stats, history: StatsHistory(), screen: nil)
                .contains { $0.hasPrefix("Decoder") }
        )
    }
}
