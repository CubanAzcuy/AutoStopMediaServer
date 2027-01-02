// swiftlint:disable line_length - test fixtures and expected output, kept as they are on the wire or the screen
import XCTest

@testable import ScreenFallback

final class ReplacedFilesTests: XCTestCase {
    func testAPlatformsOwnFileReplacesTheGeneralOneThereOnly() {
        let files = [
            "m/ui/Bar.swift", "m/ui/linux/Bar.swift", "m/ui/Other.swift", "m/ui/apple/Only.swift",
        ]
        XCTAssertEqual(
            replacedFiles(in: files, settings: fixtureSettings),
            ["linux": ["m/ui/Bar.swift"]],
        )
    }

    func testAPlatformsOwnFormVersionReplacesTheFormsVersion() {
        let files = ["m/ui/tv/HomeTv.swift", "m/ui/tv/android/HomeTv.swift"]
        XCTAssertEqual(
            replacedFiles(in: files, settings: fixtureSettings),
            ["android": ["m/ui/tv/HomeTv.swift"]],
        )
    }

    func testAFormVersionReplacesTheGeneralScreenWhereItIsCompiled() {
        let everywhere = replacedFiles(
            in: ["m/ui/Home.swift", "m/ui/tv/HomeTv.swift"],
            settings: fixtureSettings,
        )
        XCTAssertEqual(
            everywhere,
            [
                "android": ["m/ui/Home.swift"], "apple": ["m/ui/Home.swift"],
                "linux": ["m/ui/Home.swift"], "windows": ["m/ui/Home.swift"],
            ],
        )
        let onOne = replacedFiles(
            in: ["m/ui/Home.swift", "m/ui/tv/android/HomeTv.swift"],
            settings: fixtureSettings,
        )
        XCTAssertEqual(
            onOne,
            ["android": ["m/ui/Home.swift"]],
            "elsewhere the general screen is the only one",
        )
    }

    func testFoldersThatAreNoFormAndNamesThatAreNoVersionChangeNothing() {
        let files = [
            "m/ui/Home.swift", "m/ui/panels/Home.swift", "m/ui/tv/Home.swift", "m/ui/tv/Tv.swift",
            "m/ui/shelf/HomeTv.swift",
        ]
        XCTAssertEqual(replacedFiles(in: files, settings: fixtureSettings), [:])
    }

    func testTheManifestsBlockIsRewrittenOnlyWhenItDiffers() throws {
        let manifest = "let before = 1\n" + manifestBlock([:]) + "\nlet after = 2\n"
        XCTAssertNil(try refreshed(manifest: manifest, replaced: [:], file: "Package.swift"))
        let next = try XCTUnwrap(
            try refreshed(
                manifest: manifest,
                replaced: ["linux": ["m/ui/Bar.swift"]],
                file: "Package.swift",
            )
        )
        XCTAssertTrue(next.hasPrefix("let before = 1\n// screen-fallback:begin"))
        XCTAssertTrue(
            next.contains(
                "    \"linux\": [\n        \"m/ui/Bar.swift\",\n    ],\n]\n// screen-fallback:end\nlet after = 2\n"
            )
        )
        XCTAssertNil(
            try refreshed(
                manifest: next,
                replaced: ["linux": ["m/ui/Bar.swift"]],
                file: "Package.swift",
            )
        )
        XCTAssertThrowsError(
            try refreshed(manifest: "let nothing = 0", replaced: [:], file: "Package.swift")
        )
    }

    func testACheckFailsUntilTheManifestIsRefreshed() throws {
        let fixture = Fixture()
        fixture.write("Package.swift", manifestBlock([:]) + "\n")
        fixture.write("source/m/ui/Bar.swift", "func Bar() {}\n")
        XCTAssertNoThrow(try checkManifest(package: fixture.folder, settings: fixtureSettings))
        fixture.write("source/m/ui/linux/Bar.swift", "func Bar() {}\n")
        XCTAssertThrowsError(try checkManifest(package: fixture.folder, settings: fixtureSettings))
        { error in
            XCTAssertTrue("\(error)".contains("run `screen-fallback refresh`"), "\(error)")
        }
    }
}
