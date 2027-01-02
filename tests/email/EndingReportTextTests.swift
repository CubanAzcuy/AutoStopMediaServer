import CoreStorageApi
import SdkApi
import XCTest

@testable import DataEmailImpl

final class EndingReportTextTests: XCTestCase {
    private let report = StoredEndingReport(
        baseUrl: "http://den/",
        accountId: "u1",
        accountName: "Sam",
        itemId: "abc",
        title: "The Blue Kettle",
        filePath: nil,
        positionMs: 3_723_000,
        runtimeMs: nil,
        reportedAtMillis: 0,
    )

    func testAJellyfinReportLinksToTheTitle() {
        XCTAssertEqual(
            endingReportBody(report, kind: .jellyfin, whenReported: "today"),
            [
                "The Blue Kettle ends wrong.",
                "",
                "Reported by: Sam",
                "When: today",
                "Where it was: 1:02:03 of unknown",
                "Open it: http://den/web/#/details?id=abc",
                "Item id: abc",
            ]
            .joined(separator: "\n"),
        )
    }

    func testPlexAndAForgottenServerGetNoLink() {
        XCTAssertFalse(
            endingReportBody(report, kind: .plex, whenReported: "today").contains("Open it")
        )
        XCTAssertFalse(
            endingReportBody(report, kind: nil, whenReported: "today").contains("Open it")
        )
    }

    func testTheLengthIsSaidWhenKnown() {
        var known = report
        known.positionMs = 59_999
        known.runtimeMs = 7_200_000
        XCTAssertTrue(
            endingReportBody(known, kind: nil, whenReported: "today")
                .contains("Where it was: 0:00:59 of 2:00:00")
        )
    }
}
