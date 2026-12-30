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

    /// Each frame while any wait: fills in what `TapeStubRules` says, by how fast the wall moves.
    @MainActor
    func run(_ state: LazyGridState, pitch: CGFloat) async {
        var speed = ScrollSpeed()
        while !waiting.isEmpty {
            guard let time = try? await withFrameNanos({ $0 }) else { return }
            let at = wallPosition(state, pitch: pitch)
            speed.add(rows: at.rows, at: Double(time) / 1_000_000_000)
            for index in TapeStubRules.fillNow(waiting: Array(waiting.keys), middle: at.middle, rowsPerSecond: speed.rowsPerSecond) {
                waiting.removeValue(forKey: index)?()
            }
        }
        busy.value = false
    }
}

/// Runs `filler`, apart from the wall so that only this composes again when it starts and stops.
@Composable
func TapeFillLoop(_ filler: TapeFiller, state: LazyGridState, pitch: CGFloat) {
    let busy = filler.busy.value
    LaunchedEffect(busy) { _ in
        if busy { await filler.run(state, pitch: pitch) }
    }
}
