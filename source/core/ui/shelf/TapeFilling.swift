import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// How far a wall has scrolled, in rows, the index of the item in the middle of the window, and how
/// many items on each side of it are filled whole.
struct WallPosition {
    let rows: Double
    let middle: Int
    let reach: Int
}

/// The tapes of one wall, by their index: those that are stubs and wait, and those filled in.
final class TapeFiller {
    /// A tape's two ways: filled in, and back to a stub.
    struct Tape {
        let fill: () -> Void
        let empty: () -> Void
    }

    private var waiting: [Int: Tape] = [:]
    private var filled: [Int: Tape] = [:]
    /// Whether there may be something to do: `TapeFillLoop` runs while so.
    let busy = mutableStateOf(false)

    func wait(_ index: Int, fill: @escaping () -> Void, empty: @escaping () -> Void) {
        waiting[index] = Tape(fill: fill, empty: empty)
        if !busy.value { busy.value = true }
    }

    func leave(_ index: Int) {
        waiting[index] = nil
        filled[index] = nil
    }

    /// The wall moved: stubs composed ahead may be within reach now, and filled tapes out of it.
    func wake() { if !busy.value && !(waiting.isEmpty && filled.isEmpty) { busy.value = true } }

    /// Each frame while there is something to do: what `TapeStubRules` says, by how fast the wall
    /// moves.
    @MainActor
    func run(_ state: LazyGridState, pitch: CGFloat) async {
        var speed = ScrollSpeed()
        while !(waiting.isEmpty && filled.isEmpty) {
            guard let time = try? await withFrameNanos({ $0 }) else { return }
            let at = wallPosition(state, pitch: pitch)
            speed.add(rows: at.rows, at: Double(time) / 1_000_000_000)
            let due = TapeStubRules.fillNow(
                waiting: Array(waiting.keys),
                middle: at.middle,
                reach: at.reach,
                rowsPerSecond: speed.rowsPerSecond,
            )
            for index in due {
                guard let tape = waiting.removeValue(forKey: index) else { continue }
                filled[index] = tape
                tape.fill()
            }
            let gone = TapeStubRules.emptyNow(
                filled: Array(filled.keys),
                middle: at.middle,
                reach: at.reach,
            )
            for index in gone {
                guard let tape = filled.removeValue(forKey: index) else { continue }
                waiting[index] = tape
                tape.empty()
            }
            // Nothing to do until the wall moves or another stub arrives.
            if due.isEmpty, gone.isEmpty, let speeds = speed.rowsPerSecond, speeds == 0 { break }
        }
        busy.value = false
    }
}

/// Runs `filler`, apart from the wall so that only this composes again when it starts and stops.
@Composable
func TapeFillLoop(_ filler: TapeFiller, state: LazyGridState, pitch: CGFloat) {
    let busy = filler.busy.value
    LaunchedEffect(state.firstVisibleItemIndex) { _ in filler.wake() }
    LaunchedEffect(busy) { _ in
        if busy { await filler.run(state, pitch: pitch) }
    }
}
