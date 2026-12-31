@testable import SdkJellyfin
import XCTest

final class BrowserFilesTests: XCTestCase {
    func testFilesByContainerAndCodecs() {
        XCTAssertTrue(MadeBrowser.safari.playsFile(container: "mp4", video: "h264", audio: "aac"))
        XCTAssertFalse(MadeBrowser.safari.playsFile(container: "mkv", video: "h264", audio: "aac"))
        XCTAssertTrue(MadeBrowser.chrome.playsFile(container: "mkv", video: "h264", audio: nil))
        XCTAssertFalse(MadeBrowser.chrome.playsFile(container: "mp4", video: "h264", audio: "dca"))
        XCTAssertFalse(MadeBrowser.chrome.playsFile(container: "avi", video: "mpeg4", audio: "mp3"))
    }

    func testNames() {
        XCTAssertEqual(MadeBrowser.chrome.name, "Chrome")
        XCTAssertEqual(MadeBrowser.safari.name, "Safari")
    }
}
