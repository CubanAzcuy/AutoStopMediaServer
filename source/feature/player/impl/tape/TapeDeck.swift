import SwiftMultiplatformRuntime

/// What `TapeDeck` runs: a video that plays faster, or steps back.
protocol Tape: AnyObject {
    /// Where it is now, in ms.
    var positionMs: Int64 { get }

    func fastForward(speed: Float)
    func startRewind()
    func rewind(toMs: Int64)
    func playNormally(paused: Bool)
}

/// Rewind and fast forward, like a tape's: fast forward plays faster; rewind (a player can't play backwards) pauses and steps the picture
/// back every `tick`.
final class TapeDeck {
    /// How often rewinding moves the picture back.
    static let tick = Duration.milliseconds(300)

    /// How it's running; nil when playing normally.
    let scan: MutableState<TapeScan?> = mutableStateOf(nil)

    private let tape: any Tape
    private let wait: @Sendable (Duration) async throws -> Void
    private var rewinding: Task<Void, Never>?

    init(
        tape: any Tape,
        wait: @escaping @Sendable (Duration) async throws -> Void = {
            try await Task.sleep(for: $0)
        },
    ) {
        self.tape = tape
        self.wait = wait
    }

    /// Rewind or fast forward pressed: the next speed that way (see `TapeScan.after`).
    func press(_ direction: TapeDirection) { run(TapeScan.after(scan.value, direction)) }

    func playNormally() { run(nil) }

    /// The screen is going: nothing more is moved.
    func stop() {
        rewinding?.cancel()
    }

    private func run(_ next: TapeScan?) {
        rewinding?.cancel()
        scan.value = next
        guard let next else {
            tape.playNormally(paused: false)
            return
        }
        switch next.direction {
            case .fastForward: tape.fastForward(speed: next.speed)
            case .rewind:
                tape.startRewind()
                rewinding = Task { @MainActor [weak self] in await self?.rewind(speed: next.speed) }
        }
    }

    /// Back to the start at `speed`, then stops there, paused, like a tape.
    private func rewind(speed: Float) async {
        // Its own count: each seek lands on the nearest whole picture, not exactly here.
        var rewoundTo = tape.positionMs
        let stepMs = Int64(Float(300) * speed)
        while rewoundTo > 0 {
            do { try await wait(Self.tick) } catch { return }
            if Task.isCancelled { return }
            rewoundTo -= stepMs
            tape.rewind(toMs: rewoundTo)
        }
        scan.value = nil
        tape.playNormally(paused: true)
        tape.rewind(toMs: 0)
    }
}
