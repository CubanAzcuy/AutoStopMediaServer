package gives.robert.lgtv.testing

import kotlin.time.Clock
import kotlin.time.Instant

/** A [Clock] that says [nowMillis] (epoch milliseconds) until a test moves it. */
class TestClock(var nowMillis: Long = 0L) : Clock {
    override fun now(): Instant = Instant.fromEpochMilliseconds(nowMillis)
}
