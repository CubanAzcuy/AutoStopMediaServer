import CoreHostImpl
import CoreOutsidePlayerImpl
import FeaturePlayerApi
import Foundation
import XCTest

@testable import CoreOutsidePlayerMpv
@testable import SharedApp

/// The engine against a real mpv, with no window and no sound. Not part of the usual run: it needs
/// mpv, and a local server that wants a header and answers byte ranges. Set HG_REAL_MPV_URL to the
/// clip's address, HG_REAL_MPV_HEADER to "Name: value", and HG_REAL_MPV_SECONDS to the clip's
/// length.
@MainActor
final class RealMpvTests: XCTestCase {
    private func until(_ what: String, seconds: Double = 15, _ isIt: () -> Bool) async {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if isIt() { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("Never came: \(what)")
    }

    func testHeadersStartSeekPauseEndAndShutdown() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let url = environment["HG_REAL_MPV_URL"],
            let header = environment["HG_REAL_MPV_HEADER"],
            let length = environment["HG_REAL_MPV_SECONDS"].flatMap(Double.init)
        else {
            throw XCTSkip("no local server given")
        }
        let name = String(header.prefix { $0 != ":" })
        let value = String(header.dropFirst(name.count + 1)).trimmingCharacters(in: .whitespaces)
        let engines = MpvEngines(
            programs: SystemProgramFinder(),
            processes: SystemPlayerProcesses(),
            channels: SystemPlayerChannels(),
            hints: SystemInstallHints(),
            extraOptions: ["--vo=null", "--ao=null"],
        )
        XCTAssertNil(engines.missing)
        let engine = try XCTUnwrap(engines.makeEngine(options: VideoEngineOptions()) as? MpvEngine)
        let processId = try XCTUnwrap(engine.process?.processId)

        // Without the header the server refuses: the engine says it failed.
        engine.open(
            VideoSource(
                url: url,
                headers: [:],
                startPositionMs: 0,
                title: "Clip",
                isHls: false,
                subtitle: nil,
            )
        )
        await until("the refused load fails") {
            if case .failed = engine.status { true } else { false }
        }

        // With it, from 12 s in.
        engine.open(
            VideoSource(
                url: url,
                headers: [name: value],
                startPositionMs: 12_000,
                title: "Clip",
                isHls: false,
                subtitle: nil,
            )
        )
        await until("it plays") { engine.status == .playing }
        XCTAssertGreaterThanOrEqual(engine.positionMs, 11_500, "it started where it was asked to")
        XCTAssertLessThan(engine.positionMs, 15_000)
        await until("the length is known") { engine.durationMs > 0 }
        XCTAssertEqual(Double(engine.durationMs) / 1000, length, accuracy: 0.5)
        XCTAssertTrue(engine.tracks.contains { $0.kind == .video && $0.isSelected })
        XCTAssertTrue(engine.tracks.contains { $0.kind == .audio && $0.isSelected })
        let arguments = try shell("/bin/ps", ["-o", "args=", "-p", "\(processId)"])
        XCTAssertTrue(arguments.contains("--input-ipc-server="), arguments)
        XCTAssertFalse(arguments.contains(value), "the header is in no argument")
        XCTAssertFalse(arguments.contains(url), "nor is the address")

        engine.pause()
        await until("it is paused") { engine.status == .paused }
        XCTAssertFalse(engine.playWhenReady)
        let pausedAt = engine.positionMs
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(engine.positionMs, pausedAt, "a paused player stays where it is")

        engine.seek(toMs: 20_000, exact: true)
        await until("the seek lands") {
            engine.status == .paused && abs(engine.positionMs - 20_000) < 300
        }
        engine.play()
        await until("it plays on") { engine.status == .playing && engine.positionMs > 20_300 }
        XCTAssertTrue(engine.playWhenReady)

        // Near the end, then to it.
        engine.seek(toMs: Int64(length * 1000) - 1_500, exact: true)
        await until("the end") { engine.status == .ended }
        XCTAssertEqual(Double(engine.positionMs) / 1000, length, accuracy: 0.5)
        // From the start again, as the presenter does after the end.
        engine.seek(toMs: 0, exact: true)
        engine.play()
        await until("it plays again") { engine.status == .playing && engine.positionMs < 3_000 }

        engine.release()
        await engines.allClosed()
        XCTAssertEqual(kill(processId, 0), -1, "no mpv is left")
        let stillThere = try shell("/bin/ps", ["-o", "args=", "-p", "\(processId)"])
        XCTAssertEqual(stillThere.trimmingCharacters(in: .whitespacesAndNewlines), "")
        let socket = String(
            arguments.split(separator: " ").first { $0.hasPrefix("--input-ipc-server=") }?
                .dropFirst("--input-ipc-server=".count) ?? ""
        )
        XCTAssertFalse(socket.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: socket), "no socket is left")
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: (socket as NSString).deletingLastPathComponent),
            "nor its folder",
        )
    }

    /// The viewer closes mpv themselves: the engine says it went away, and nothing is left.
    func testAPlayerThatGoesAwayIsNoticed() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let url = environment["HG_REAL_MPV_URL"],
            let header = environment["HG_REAL_MPV_HEADER"]
        else { throw XCTSkip("no local server given") }
        let name = String(header.prefix { $0 != ":" })
        let value = String(header.dropFirst(name.count + 1)).trimmingCharacters(in: .whitespaces)
        let engines = MpvEngines(
            programs: SystemProgramFinder(),
            processes: SystemPlayerProcesses(),
            channels: SystemPlayerChannels(),
            hints: SystemInstallHints(),
            extraOptions: ["--vo=null", "--ao=null"],
        )
        let engine = try XCTUnwrap(engines.makeEngine(options: VideoEngineOptions()) as? MpvEngine)
        let process = try XCTUnwrap(engine.process)
        engine.open(
            VideoSource(
                url: url,
                headers: [name: value],
                startPositionMs: 0,
                title: "Clip",
                isHls: false,
                subtitle: nil,
            )
        )
        await until("it plays") { engine.status == .playing }
        kill(process.processId, SIGTERM)
        await until("it is noticed") { engine.wentAway }
        XCTAssertEqual(engine.status, .idle)
        engine.release()
        await engines.allClosed()
        XCTAssertTrue(process.hasEnded)
    }

    private func shell(_ program: String, _ arguments: [String]) throws -> String {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = arguments
        process.standardOutput = output
        try process.run()
        process.waitUntilExit()
        return String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    }
}
