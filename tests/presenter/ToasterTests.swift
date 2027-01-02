import CorePresenter
import XCTest

final class ToasterTests: XCTestCase {
    /// As on a turn of the phone: the new activity can come before the old one is gone.
    func testTheNewestHostShows_andAMessageWithoutOneWaits() {
        let toaster = Toaster()
        var old: [String] = []
        var new: [String] = []
        toaster.show("lost")
        toaster.show("one")
        let stopOld = toaster.attach { old.append($0) }
        let stopNew = toaster.attach { new.append($0) }
        stopOld()
        toaster.show("two")
        XCTAssertEqual(old, ["one"])
        XCTAssertEqual(new, ["two"])
        stopNew()
        toaster.show("three")
        XCTAssertEqual(new, ["two"])
        _ = toaster.attach { new.append($0) }
        XCTAssertEqual(new, ["two", "three"])
    }
}
