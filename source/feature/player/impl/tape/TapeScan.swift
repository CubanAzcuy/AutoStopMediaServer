/// Which way the tape is running fast.
public enum TapeDirection: Hashable, Sendable { case rewind, fastForward }

/// The tape running fast: `direction` at `speed` times normal.
public struct TapeScan: Hashable, Sendable {
    /// Each press of the same button: 1.5×, 3×, 6×, then back to playing.
    public static let speeds: [Float] = [1.5, 3, 6]

    public var direction: TapeDirection
    public var speed: Float

    public init(_ direction: TapeDirection, _ speed: Float) {
        self.direction = direction
        self.speed = speed
    }

    /// After pressing `pressed` while `current` runs: the same way steps up through `speeds` (past
    /// the last: nil, playing again); the other way starts that way at the first speed.
    public static func after(_ current: TapeScan?, _ pressed: TapeDirection) -> TapeScan? {
        guard let current, current.direction == pressed else {
            return TapeScan(pressed, speeds[0])
        }
        let next = (speeds.firstIndex(of: current.speed) ?? -1) + 1
        return next < speeds.count ? TapeScan(pressed, speeds[next]) : nil
    }

    /// What the screen shows while it runs: "◀◀ 3×", "▶▶ 1.5×".
    public var label: String {
        let arrows = direction == .rewind ? "◀◀" : "▶▶"
        let times =
            speed.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(speed)) : String(speed)
        return "\(arrows) \(times)×"
    }
}
