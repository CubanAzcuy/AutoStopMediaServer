package gives.robert.lgtv.feature.player.impl

/** Which way the tape is running fast. */
enum class TapeDirection { REWIND, FAST_FORWARD }

/** The tape running fast: [direction] at [speed] times normal. */
data class TapeScan(val direction: TapeDirection, val speed: Float) {

    companion object {
        /** Each press of the same button: 1.5×, 3×, 6×, then back to playing. */
        val SPEEDS = listOf(1.5f, 3f, 6f)

        /**
         * After pressing [pressed] while [current] runs: the same way steps up through [SPEEDS]
         * (past the last: null, playing again); the other way starts that way at the first speed.
         */
        fun after(current: TapeScan?, pressed: TapeDirection): TapeScan? {
            if (current == null || current.direction != pressed) return TapeScan(pressed, SPEEDS.first())
            val next = SPEEDS.indexOf(current.speed) + 1
            return SPEEDS.getOrNull(next)?.let { TapeScan(pressed, it) }
        }
    }

    /** What the screen shows while it runs: "◀◀ 3×", "▶▶ 1.5×". */
    val label: String
        get() {
            val arrows = if (direction == TapeDirection.REWIND) "◀◀" else "▶▶"
            val times = if (speed % 1f == 0f) speed.toInt().toString() else speed.toString()
            return "$arrows $times×"
        }
}
