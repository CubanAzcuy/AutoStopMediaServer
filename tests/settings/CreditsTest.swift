import FeatureSettingsImpl
import XCTest

/// The Kotlin `CreditsTest`, over the lists built into the app (there is no generated JSON to read here). The Kotlin screenshot tests and
/// previews are not ported.
final class CreditsTest: XCTestCase {
    func testOpenSourceIsSortedByNameIgnoringCase() {
        let names = openSourceCredits.map { $0.name.lowercased() }
        XCTAssertEqual(names, names.sorted())
        XCTAssertEqual(Set(names).count, names.count)
    }

    func testDetailShowsTheLicense() {
        let database = openSourceCredits.first { $0.name == "GRDB.swift" }
        XCTAssertEqual(database?.detail, "MIT")
        XCTAssertEqual(database?.url, "https://github.com/groue/GRDB.swift")
    }

    func testNoticesHoldTheFullLicenseText() {
        for credit in openSourceCredits {
            XCTAssertGreaterThan(credit.notice.count, 200, credit.name)
        }
        // Only the Apple build's player brings libzvbi.
        #if canImport(Darwin)
        let player = openSourceCredits.first { $0.name == "libzvbi" }
        XCTAssertTrue(player?.notice.contains("GNU LESSER GENERAL PUBLIC LICENSE") == true)
        XCTAssertTrue(player?.notice.contains("New Mexico State University") == true)
        #endif
    }

    func testArtCreditsVecteezy() {
        XCTAssertTrue(
            artCredits.contains {
                $0.detail.contains("Vecteezy") && $0.url == "https://www.vecteezy.com"
            }
        )
    }

    func testNoEmailAddressesInTheCredits() {
        for credit in openSourceCredits + artCredits {
            XCTAssertNil(
                credit.notice.range(
                    of: "[A-Za-z0-9._+-]+@[A-Za-z0-9-]+\\.[A-Za-z]+",
                    options: .regularExpression,
                ),
                credit.name,
            )
        }
    }

    /// A library added to the app must be credited here (this computer's build: the Apple list).
    func testEveryLibraryOfTheBuildIsCredited() throws {
        // Only used to build, not linked, or only in the Android, Linux and web builds.
        let notHere: Set<String> = [
            "swift-syntax", "swift-argument-parser", "smbclient", "swift-multiplatform-android",
            "swift-multiplatform-player", "javascriptkit",
        ]
        let resolved = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Package.resolved")
        let pins = try JSONDecoder()
            .decode(Resolved.self, from: Data(contentsOf: resolved.standardized)).pins
        let addresses = openSourceCredits.compactMap { $0.url?.lowercased() }
        for pin in pins where !notHere.contains(pin.identity) {
            let address = pin.location.lowercased()
                .replacingOccurrences(of: ".git", with: "", options: [.backwards, .anchored])
            XCTAssertTrue(addresses.contains(address), pin.identity)
        }
    }

    func testParagraphsSplitAtEmptyLines() {
        XCTAssertEqual(
            paragraphs(of: "One\ntwo\n\nThree\n\n\nFour"),
            ["One\ntwo", "Three", "\nFour"],
        )
    }
}

private struct Resolved: Decodable {
    struct Pin: Decodable {
        let identity: String
        let location: String
    }
    let pins: [Pin]
}
