package gives.robert.lgtv.feature.accounts.impl.accounts

import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import app.cash.turbine.test
import gives.robert.lgtv.feature.main.api.Main
import gives.robert.lgtv.feature.serveradd.api.ServerAdd
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.navigation.RecordingNavigator.Call.GoTo
import gives.robert.lgtv.navigation.RecordingNavigator.Call.Push
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.data.account.impl.DefaultAccountRepository
import gives.robert.lgtv.data.account.impl.DefaultSubAccountRepository
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.storage.api.ServerStore
import gives.robert.lgtv.testing.FakeAccountLockStore
import gives.robert.lgtv.testing.FakeServerStore
import gives.robert.lgtv.testing.FakeSignInManager
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test

class AccountsPresenterTest {
    private val den = SavedServer("http://den", ServerKind.JELLYFIN, "Den", addedAtMillis = 0, lastUsedAtMillis = 0)
    private val attic = SavedServer("http://attic", ServerKind.PLEX, "Attic", addedAtMillis = 0, lastUsedAtMillis = 0)
    private val rob = SavedUser("http://den", "u1", "Rob", imageUrl = null, accessToken = "token-1", lastUsedAtMillis = 0)
    private val ana = SavedUser("http://den", "u2", "Ana", imageUrl = null, accessToken = "token-2", lastUsedAtMillis = 0)

    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    private fun presenter(store: ServerStore, locks: FakeAccountLockStore, signInManager: FakeSignInManager) =
        AccountsPresenter(DefaultAccountRepository(store, locks, signInManager), signInManager, DefaultLoadingPhrases())

    @Test
    fun aRowPerUserAndOneForAServerWithNoOne() = runTest {
        val presenter = presenter(FakeServerStore(listOf(den, attic), listOf(rob, ana)), FakeAccountLockStore(), FakeSignInManager())
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(Channel<AccountsEvent>().receiveAsFlow(), RecordingNavigator()) }.test {
            var state = awaitItem()
            while (state.loadingMessage != null) state = awaitItem()
            assertEquals(listOf("Den" to "Rob", "Den" to "Ana", "Attic" to null), state.rows.map { row -> row.serverName to row.user?.name })
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun pickingAUserSignsThemInAndPickingAnEmptyServerSignsSomeoneIn() = runTest {
        val store = FakeServerStore(listOf(den, attic), listOf(rob))
        val signInManager = FakeSignInManager()
        val navigator = RecordingNavigator()
        val presenter = presenter(store, FakeAccountLockStore(), signInManager)
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(Channel<AccountsEvent>().receiveAsFlow(), navigator) }.test {
            var state = awaitItem()
            while (state.loadingMessage != null) state = awaitItem()
            state.onAccountClick(state.rows.first { row -> row.serverName == "Den" })
            state.onAccountClick(state.rows.first { row -> row.serverName == "Attic" })
            state.onAddServerClick()
            while (navigator.calls.size < 3) awaitItem()
            cancelAndIgnoreRemainingEvents()
        }
        assertEquals("token-1", signInManager.started.single().session.accessToken)
        assertEquals(listOf("http://den" to "u1"), store.touched)
        assertEquals(listOf(GoTo(Main()), Push(ServerAdd("http://attic")), Push(ServerAdd())), navigator.calls)
    }

    @Test
    fun aPinIsAskedForAndAWrongOneTriesAgain() = runTest {
        val locks = FakeAccountLockStore()
        // Rob, signed in, sets his PIN and makes Mia's account (6 and under).
        val robsAccounts = DefaultSubAccountRepository(PrimaryAccountOwner(den, rob), locks)
        robsAccounts.setPin("1234")
        val mia = robsAccounts.addSubAccount("Mia", pin = "1111", maxAge = 6)
        val signInManager = FakeSignInManager()
        val presenter = presenter(FakeServerStore(listOf(den), listOf(rob)), locks, signInManager)
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(Channel<AccountsEvent>().receiveAsFlow(), RecordingNavigator()) }.test {
            var state = awaitItem()
            while (state.loadingMessage != null) state = awaitItem()
            assertEquals(listOf("Rob" to null, "Rob" to "Mia"), state.rows.map { row -> row.user?.name to row.subAccount?.name })

            state.onAccountClick(state.rows.first { row -> row.subAccount?.id == mia.id })
            while (state.pinPrompt == null) state = awaitItem()
            assertEquals("Enter Mia's PIN", state.pinPrompt?.title)
            state.pinPrompt!!.onEntered("1234")
            while (state.pinPrompt?.message == null) state = awaitItem()
            state.pinPrompt!!.onEntered("1111")
            while (state.pinPrompt != null) state = awaitItem()
            cancelAndIgnoreRemainingEvents()
        }
        assertEquals(6, (signInManager.started.single() as SubAccountSession).subAccount.maxAge)
    }
}
