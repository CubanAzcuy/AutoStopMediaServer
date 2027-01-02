import CoreUILogic
import Testing

struct TapeStubsTests {
    @Test func theSpeedIsOverTheLastMoment() {
        var speed = ScrollSpeed()
        #expect(speed.rowsPerSecond == nil)
        speed.add(rows: 0, at: 0)
        #expect(speed.rowsPerSecond == nil)
        speed.add(rows: 1, at: 0.1)
        #expect(abs(speed.rowsPerSecond! - 10) < 0.001)
        // Standing still: what was before the last moment no longer counts.
        for step in 1...20 { speed.add(rows: 1, at: 0.1 + Double(step) / 60) }
        #expect(speed.rowsPerSecond == 0)
    }

    @Test func aWheelsStepsDoNotReadAsStanding() {
        var speed = ScrollSpeed()
        // Three rows every 60 ms, looked at each frame.
        for frame in 0...30 { speed.add(rows: Double(frame / 4) * 3, at: Double(frame) / 60) }
        #expect(speed.rowsPerSecond! > TapeStubRules.fastRowsPerSecond)
    }

    @Test func stubsFillFromTheMiddleAFewAtATime() {
        let waiting = Array(0..<40)
        let first = TapeStubRules.fillNow(
            waiting: waiting,
            middle: 20,
            reach: 100,
            rowsPerSecond: 0,
        )
        #expect(first.count == TapeStubRules.fillsPerFrame)
        #expect(first.prefix(3) == [20, 19, 21])
        #expect(
            TapeStubRules.fillNow(waiting: waiting, middle: 20, reach: 100, rowsPerSecond: 30)
                .isEmpty
        )
        #expect(
            TapeStubRules.fillNow(waiting: waiting, middle: 20, reach: 100, rowsPerSecond: nil)
                .isEmpty
        )
        #expect(
            TapeStubRules.fillNow(waiting: [], middle: 0, reach: 100, rowsPerSecond: 0).isEmpty
        )
        // Filled tapes far away go back to stubs, a few at a time; nothing does before the window
        // is known.
        #expect(
            TapeStubRules.emptyNow(filled: [0, 79, 81, 500], middle: 0, reach: 40) == [81, 500]
        )
        #expect(
            TapeStubRules.emptyNow(filled: Array(100..<120), middle: 0, reach: 40) == [
                100, 101, 102, 103,
            ]
        )
        #expect(TapeStubRules.emptyNow(filled: [500], middle: 0, reach: 0).isEmpty)
        // Stubs far from the window stay stubs.
        #expect(
            TapeStubRules.fillNow(waiting: [0, 500], middle: 0, reach: 40, rowsPerSecond: 0) == [0]
        )
    }
}
