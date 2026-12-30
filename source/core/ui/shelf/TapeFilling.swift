import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The stubs of one wall that wait to be filled in, by their index.
final class TapeFiller {
    private var waiting: [Int: () -> Void] = [:]
    /// Whether any wait: `TapeFillLoop` runs while they do.
    let busy = mutableStateOf(false)

    func wait(_ index: Int, fill: @escaping () -> Void) {
        waiting[index] = fill
        if !busy.value { busy.value = true }
    }

    func leave(_ index: Int) { waiting[index] = nil }

    /// The wall moved: stubs composed ahead may be within reach now.
    func wake() { if !waiting.isEmpty && !busy.value { busy.value = true } }

    /// Each frame while any wait: fills in what `TapeStubRules` says, by how fast the wall moves.
    @MainActor
    func run(_ state: LazyGridState, pitch: CGFloat) async {
        var speed = ScrollSpeed()
        while !waiting.isEmpty {
            guard let time = try? await withFrameNanos({ $0 }) else { return }
            let at = wallPosition(state, pitch: pitch)
            speed.add(rows: at.rows, at: Double(time) / 1_000_000_000)
            let due = TapeStubRules.fillNow(waiting: Array(waiting.keys), middle: at.middle, reach: at.reach,
                                            rowsPerSecond: speed.rowsPerSecond)
            for index in due { waiting.removeValue(forKey: index)?() }
            // What is left is out of reach: nothing to do until the wall moves or another stub arrives.
            if due.isEmpty, let speeds = speed.rowsPerSecond, speeds == 0 { break }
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
