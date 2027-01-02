import Foundation

@testable import ScreenFallback

let fixtureSettings = Settings(
    roots: ["source"],
    platforms: ["android", "apple", "linux", "windows"],
    groups: [
        FormGroup(
            forms: ["phone", "tv", "desktop"],
            fallback: ["desktop": "tv"],
            current: "LocalForm.current",
            imports: ["Forms"],
            module: "Controls",
        ),
        FormGroup(
            forms: ["narrow", "wide"],
            current: "WindowForm(columns: columns())",
            module: "TextControls",
        ),
    ],
)

/// A folder of files that is gone when the test is over.
final class Fixture {
    let folder: String

    init() {
        folder = NSTemporaryDirectory() + "screen-fallback-" + UUID().uuidString
    }

    deinit { try? FileManager.default.removeItem(atPath: folder) }

    func write(_ path: String, _ text: String) {
        let file = URL(fileURLWithPath: folder + "/" + path)
        // swiftlint:disable:next force_try - test set-up: a crash is a failure
        try! FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true,
        )
        // swiftlint:disable:next force_try - test set-up: a crash is a failure
        try! text.write(to: file, atomically: true, encoding: .utf8)
    }
}
