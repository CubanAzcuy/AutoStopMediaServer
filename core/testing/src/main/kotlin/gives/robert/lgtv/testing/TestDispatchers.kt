package gives.robert.lgtv.testing

import gives.robert.lgtv.coroutines.AppDispatchers
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.test.UnconfinedTestDispatcher

/** Every kind of work on the test's one [dispatcher], so nothing runs on real threads. */
class TestDispatchers(dispatcher: CoroutineDispatcher = UnconfinedTestDispatcher()) : AppDispatchers {
    override val main: CoroutineDispatcher = dispatcher
    override val io: CoroutineDispatcher = dispatcher
    override val default: CoroutineDispatcher = dispatcher
}
