// swiftlint:disable line_length - fixtures and expected output, as on the wire or screen
import XCTest

@testable import ScreenFallback

final class ChoosersTests: XCTestCase {
    private let wide =
        "import Runtime\n\n/// Side by side.\n@Composable\npublic func PanelsWide(left: @escaping (Modifier) -> Void, _ count: inout Int) {\n}\n"
    private let narrow =
        "import Runtime\nimport Text\n\n@Composable\npublic func PanelsNarrow(left: @escaping (Modifier) -> Void,\n                         _ count: inout Int) {\n}\n"

    func testAChooserCallsEachFormsVersionAndPassesEveryParameterOn() throws {
        let fixture = Fixture()
        fixture.write("list/wide/PanelsWide.swift", wide)
        fixture.write("list/narrow/PanelsNarrow.swift", narrow)
        fixture.write("Other.swift", "func other() {}\n")
        let written = try choosers(
            module: "Lists",
            folder: fixture.folder,
            compiled: [
                "list/wide/PanelsWide.swift", "list/narrow/PanelsNarrow.swift", "Other.swift",
            ],
            settings: fixtureSettings,
        )
        let text = written.choosers
        XCTAssertEqual(
            written.generals,
            [
                "PanelsGeneral.generated.swift":
                    "// Written by screen-fallback: Panels has no general screen.\n"
            ],
        )
        XCTAssertTrue(text.contains("import Runtime\nimport Text\nimport TextControls\n"), text)
        // The chooser under test keeps an inout parameter: it is text, not a composable.
        // swiftlint:disable compose_mutable_parameters
        XCTAssertTrue(
            text.contains(
                """
                @Composable
                public func Panels(left: @escaping (Modifier) -> Void,
                                         _ count: inout Int) {
                    switch WindowForm(columns: columns()) {
                    case .narrow: PanelsNarrow(left: left, &count)
                    case .wide: PanelsWide(left: left, &count)
                    }
                }
                """
            ),
            text,
        )
        // swiftlint:enable compose_mutable_parameters
    }

    func testTheModuleThatDeclaresTheFormIsNotImportedIntoItself() throws {
        let fixture = Fixture()
        fixture.write("wide/PanelsWide.swift", wide)
        fixture.write("narrow/PanelsNarrow.swift", narrow)
        let text = try choosers(
            module: "TextControls",
            folder: fixture.folder,
            compiled: ["wide/PanelsWide.swift", "narrow/PanelsNarrow.swift"],
            settings: fixtureSettings,
        )
        .choosers
        XCTAssertFalse(text.contains("import TextControls"), text)
    }

    func testAFormWithoutAVersionFallsBackAsSetAndThenToACopyOfTheGeneralScreen() throws {
        let fixture = Fixture()
        fixture.write(
            "ui/Home.swift",
            "import UI\n\nfunc Home(_ title: String) -> Int {\n    helper()\n}\n\nprivate func helper() -> Int { 1 }\n",
        )
        fixture.write(
            "ui/tv/HomeTv.swift",
            "import UI\nfunc HomeTv(_ title: String) -> Int { 2 }\n",
        )
        let written = try choosers(
            module: "Feature",
            folder: fixture.folder,
            compiled: ["ui/tv/HomeTv.swift"],
            settings: fixtureSettings,
        )
        let text = written.choosers
        let copy = written.generals["HomeGeneral.generated.swift"] ?? ""
        XCTAssertTrue(
            copy.contains(
                "#sourceLocation(file: \"\(fixture.folder)/ui/Home.swift\", line: 1)\nimport UI\n\nfunc HomeGeneral(_ title: String) -> Int {\n    helper()\n}\n\nprivate func helper() -> Int { 1 }\n#sourceLocation()"
            ),
            copy,
        )
        XCTAssertTrue(
            text.contains(
                """
                func Home(_ title: String) -> Int {
                    switch LocalForm.current {
                    case .phone: return HomeGeneral(title)
                    case .tv: return HomeTv(title)
                    case .desktop: return HomeTv(title)
                    }
                }
                """
            ),
            text,
        )
        XCTAssertTrue(text.contains("import Controls\nimport Forms\nimport UI\n"), text)
    }

    func testOnAPlatformWithoutTheFormVersionNothingIsWritten() throws {
        let fixture = Fixture()
        fixture.write("ui/Home.swift", "func Home() {}\n")
        fixture.write("ui/tv/android/HomeTv.swift", "func HomeTv() {}\n")
        let written = try choosers(
            module: "Feature",
            folder: fixture.folder,
            compiled: ["ui/Home.swift"],
            settings: fixtureSettings,
        )
        XCTAssertFalse(written.choosers.contains("func "), written.choosers)
        XCTAssertEqual(written.generals, [:])
    }

    private func problem(_ files: [String: String], compiled: [String]) -> String {
        let fixture = Fixture()
        for (path, text) in files { fixture.write(path, text) }
        do {
            _ = try choosers(
                module: "Feature",
                folder: fixture.folder,
                compiled: compiled,
                settings: fixtureSettings,
            )
            return ""
        } catch {
            return "\(error)".replacingOccurrences(of: fixture.folder + "/", with: "")
        }
    }

    func testWhatIsWrongIsSaidWithItsFile() {
        XCTAssertEqual(
            problem(
                ["ui/tv/HomeTv.swift": "func HomeTv() {}\n"],
                compiled: ["ui/tv/HomeTv.swift"],
            ),
            "ui/tv/HomeTv.swift:1:1: error: Home has no version for `phone` and no general one: add ui/phone/HomePhone.swift or ui/Home.swift",
        )
        XCTAssertTrue(
            problem(
                [
                    "ui/tv/HomeTv.swift": "func HomeTv(a: Int) {}\n",
                    "ui/phone/HomePhone.swift": "func HomePhone(b: Int) {}\n",
                ],
                compiled: ["ui/tv/HomeTv.swift", "ui/phone/HomePhone.swift"],
            )
            .contains("every version of Home must have the same")
        )
        XCTAssertTrue(
            problem(["ui/tv/HomeTv.swift": "func Other() {}\n"], compiled: ["ui/tv/HomeTv.swift"])
                .contains("must declare `func HomeTv(…)`")
        )
        XCTAssertTrue(
            problem(
                ["ui/Home.swift": "func Home() {}\n", "ui/tv/HomeTv.swift": "func HomeTv() {}\n"],
                compiled: ["ui/Home.swift", "ui/tv/HomeTv.swift"],
            )
            .contains("Run `screen-fallback refresh`"),
            "a manifest that does not know of the version",
        )
    }
}
