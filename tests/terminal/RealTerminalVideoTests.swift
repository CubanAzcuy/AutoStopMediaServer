import CoreHostImpl
import CoreOutsidePlayerImpl
import FeaturePlayerApi
import Foundation
import SdkApi
import SwiftMultiplatformRuntime
import XCTest

@testable import CoreOutsidePlayerMpv
@testable import SharedApp
@testable import SwiftMultiplatformTerminal

/// The whole terminal app on a real terminal with a real mpv drawing the video in it; only the
/// server is not real. Not part of the usual run: it must be started in a pseudo-terminal by a
/// driver that presses the keys, with HG_REAL_TTY_URL (a local clip's address), HG_REAL_TTY_HEADER
/// ("Name: value") and HG_REAL_TTY_LOG (a file for what the engine said, ten times a second).
@MainActor
final class RealTerminalVideoTests: XCTestCase {
    func testTheAppPlaysInARealTerminalAndGetsItsScreenBack() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let url = environment["HG_REAL_TTY_URL"],
            let header = environment["HG_REAL_TTY_HEADER"], let log = environment["HG_REAL_TTY_LOG"]
        else {
            throw XCTSkip("no terminal and local server given")
        }
        let name = String(header.prefix { $0 != ":" })
        let value = String(header.dropFirst(name.count + 1)).trimmingCharacters(in: .whitespaces)
        let folder = newFolder()
        defer { try? FileManager.default.removeItem(atPath: folder) }
        let library = filledLibrary()
        library.streamAddress = url
        library.streamHeaders = [name: value]
        let engines = MpvEngines(
            programs: SystemProgramFinder(),
            processes: SystemPlayerProcesses(),
            channels: SystemPlayerChannels(),
            hints: SystemInstallHints(),
            extraOptions: ["--ao=null"],
        )
        let world = World(folder: folder, library: library, engines: engines)
        // Signed in without a terminal first; the real one then starts at the list.
        let first = await world.signedIn()
        first.close()
        world.parts.playing.picture = .thisTerminal

        let started = Date()
        let sampler = Task { @MainActor in
            var lines: [String] = []
            while !Task.isCancelled {
                if let engine = engines.engines.last {
                    lines.append(
                        String(format: "%.2f", Date().timeIntervalSince(started))
                            + " \(engine.status) \(engine.positionMs) ms"
                                + """
                                 process \(engine.process?.processId ?? 0) ended \
                                \(engine.process?.hasEnded ?? false)
                                """
                    )
                }
                try? lines.joined(separator: "\n")
                    .write(toFile: log, atomically: true, encoding: .utf8)
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        let parts = world.parts
        let code = await terminalApp(fullscreen: true, mode: .terminal) {
            let terminal = LocalTerminal.current
            LaunchedEffect(0) { _ in terminal.beforeExit { await parts.playing.finished() } }
            HourGlassTerminal(parts)
        }
        sampler.cancel()
        _ = await sampler.value

        XCTAssertEqual(code, 130, "the driver ends it with Ctrl-C")
        XCTAssertFalse(engines.engines.isEmpty, "something was played")
        for engine in engines.engines {
            XCTAssertEqual(engine.picture, .thisTerminal)
            XCTAssertEqual(engine.process?.hasEnded, true, "no mpv is left")
        }
        let events = library.reports.map(\.event)
        XCTAssertEqual(events.first, .started)
        XCTAssertEqual(events.last, .stopped)
        // What the driver did in between (a pause, a seek) it reads from these.
        print(
            "REPORTS "
                + library.reports.map { "\($0.event) \($0.position) paused \($0.paused)" }
                .joined(separator: " | ")
        )
    }
}
