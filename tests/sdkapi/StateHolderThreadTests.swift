import Foundation
import SdkApi
import XCTest

final class StateHolderThreadTests: XCTestCase {
    /// A reader is cancelled on one thread while the value changes on another. If the holder yields
    /// under its lock, the two wait for each other: the time limit then fails the test in place of
    /// letting it hang.
    func testCancellingReadersWhileTheValueChangesNeverLocks() {
        let ended = expectation(description: "every round ended")
        DispatchQueue.global()
            .async {
                for _ in 0..<300 {
                    let holder = StateHolder(0)
                    let readers = (0..<20).map { _ in Task { for await _ in holder.values {} } }
                    usleep(200)
                    let work = DispatchGroup()
                    DispatchQueue.global()
                        .async(group: work) { for number in 1...200 { holder.value = number } }
                    DispatchQueue.global()
                        .async(group: work) { for reader in readers { reader.cancel() } }
                    work.wait()
                }
                ended.fulfill()
            }
        wait(for: [ended], timeout: 60)
    }

    func testParallelUpdatesNeverGiveAReaderAnOlderValueLast() async {
        for _ in 0..<100 {
            let holder = StateHolder(0)
            let values = holder.values
            let ended = expectation(description: "the newest value arrived")
            let reader = Task {
                var last = -1
                for await value in values {
                    XCTAssertGreaterThan(value, last)
                    last = value
                    if value == 800 { break }
                }
                ended.fulfill()
            }
            DispatchQueue.global()
                .async {
                    DispatchQueue.concurrentPerform(iterations: 8) { _ in
                        for _ in 0..<100 { holder.update { $0 += 1 } }
                    }
                }
            await fulfillment(of: [ended], timeout: 10)
            reader.cancel()
        }
    }
}
