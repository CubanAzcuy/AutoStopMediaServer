package gives.robert.lgtv.testing

import gives.robert.lgtv.presenter.PresenterFactory
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionGraph
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob

/** The one [SessionGraph] for tests: who's signed in and the session's scope. It makes no presenters. */
class FakeSessionGraph(override val active: AccountSession) : SessionGraph {
    override val sessionScope: CoroutineScope = CoroutineScope(SupervisorJob())
    override val presenterFactory: PresenterFactory get() = error("a test session makes no presenters")
}
