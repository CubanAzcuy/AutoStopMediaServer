import CoreHostImpl
import CoreOutsidePlayerImpl
import FeaturePlayerApi
import Foundation
import XCTest

@testable import CoreOutsidePlayerMpv
@testable import SharedApp

/// A command killed outright stops nothing, so a real mpv has to end by itself. The command that is
/// killed is this test program started a second time, running only `testTheCommandThatIsKilled`.
/// Skipped where there is no mpv. Written for Mac and Linux.
@MainActor
final class RealMpvLifelineTests: XCTestCase {
    /// Set for the second program: the file it writes mpv's process number to.
    private static let reportVariable = "HG_LIFELINE_REPORT"

    private func until(_ what: String, seconds: Double = 15, _ isIt: () -> Bool) async {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if isIt() { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("Never came: \(what)")
    }

    private func makeEngines() -> MpvEngines {
        MpvEngines(
            programs: SystemProgramFinder(),
            processes: SystemPlayerProcesses(),
            channels: SystemPlayerChannels(),
            hints: SystemInstallHints(),
            extraOptions: ["--vo=null", "--ao=null"],
        )
    }

    /// No test of its own: the command that gets killed. It starts mpv as the app does, says which
    /// process that is, and never ends.
    func testTheCommandThatIsKilled() async throws {
        guard let report = ProcessInfo.processInfo.environment[Self.reportVariable] else {
            throw XCTSkip("only started by the test below")
        }
        let engine = try XCTUnwrap(
            makeEngines().makeEngine(options: VideoEngineOptions()) as? MpvEngine
        )
        let processId = try XCTUnwrap(engine.process?.processId)
        try "\(processId)".write(toFile: report, atomically: true, encoding: .utf8)
        while true { try? await Task.sleep(for: .seconds(60)) }
    }

    func testMpvEndsWhenItsCommandIsKilled() async throws {
        guard ProcessInfo.processInfo.environment[Self.reportVariable] == nil else {
            throw XCTSkip("this is the command to kill")
        }
        guard makeEngines().missing == nil else { throw XCTSkip("no mpv here") }
        let report = NSTemporaryDirectory() + "/hg-lifeline-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: report) }

        let command = try startCommand(report: report)
        defer { if command.isRunning { kill(command.processIdentifier, SIGKILL) } }
        await until("the command says which mpv it started", seconds: 60) {
            FileManager.default.fileExists(atPath: report)
        }
        let mpv = try XCTUnwrap(Int32(try String(contentsOfFile: report, encoding: .utf8)))
        // Left behind by a command that could not tidy up: its mpv if the test fails, and the
        // folder of its channel.
        let arguments = try shell("/bin/ps", ["-o", "args=", "-p", "\(mpv)"])
        defer {
            kill(mpv, SIGKILL)
            let socket = arguments.split(separator: " ")
                .first { $0.hasPrefix("--input-ipc-server=") }?
                .dropFirst("--input-ipc-server=".count)
            if let socket {
                try? FileManager.default.removeItem(
                    atPath: (String(socket) as NSString).deletingLastPathComponent
                )
            }
        }
        XCTAssertTrue(arguments.contains("--input-ipc-client=fd://"), arguments)

        // With its command alive, mpv stays.
        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(kill(mpv, 0), 0, "mpv plays on while its command lives")
        XCTAssertTrue(command.isRunning)

        kill(command.processIdentifier, SIGKILL)
        command.waitUntilExit()
        await until("mpv is gone", seconds: 5) { kill(mpv, 0) == -1 }
    }

    /// This test program again, running the one test that is the command.
    private func startCommand(report: String) throws -> Process {
        let name = "\(String(reflecting: Self.self))/testTheCommandThatIsKilled"
        let command = Process()
        command.executableURL = URL(fileURLWithPath: try XCTUnwrap(Bundle.main.executablePath))
        #if canImport(Darwin)
        // On a Mac the tests are a bundle that the program `xctest` loads.
        command.arguments = ["-XCTest", name, Bundle(for: Self.self).bundlePath]
        #else
        command.arguments = [name]
        #endif
        command.environment = ProcessInfo.processInfo.environment.merging([
            Self.reportVariable: report
        ]) { $1 }
        command.standardInput = FileHandle.nullDevice
        command.standardOutput = FileHandle.nullDevice
        command.standardError = FileHandle.nullDevice
        try command.run()
        return command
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
