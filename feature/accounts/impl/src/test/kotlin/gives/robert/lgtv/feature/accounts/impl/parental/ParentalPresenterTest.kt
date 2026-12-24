package gives.robert.lgtv.feature.accounts.impl.parental

import androidx.compose.ui.semantics.selected
import gives.robert.lgtv.data.account.impl.DefaultSubAccountRepository
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SubAccountLook
import gives.robert.lgtv.sdk.session.look
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.testing.FakeAccountLockStore
import gives.robert.lgtv.testing.FakeTrakt
import gives.robert.lgtv.testing.runPresenter
import gives.robert.lgtv.ui.message
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class ParentalPresenterTest {
    private val den = SavedServer("http://den", ServerKind.JELLYFIN, "Den", addedAtMillis = 0, lastUsedAtMillis = 0)
    private val rob = SavedUser("http://den", "u1", "Rob", imageUrl = null, accessToken = "token-1", lastUsedAtMillis = 0)
    private val owner = PrimaryAccountOwner(den, rob)
    private val accounts = DefaultSubAccountRepository(owner, FakeAccountLockStore())

    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    private fun presenter() = ParentalPresenter(owner, accounts, FakeTrakt())

    @Test
    fun aPinIsTypedTwiceAndThenSubAccountsCanBeAdded() = runTest {
        val running = runPresenter(presenter(), RecordingNavigator())
        assertEquals(listOf("Set PIN"), running.state.lines.map { it.label })

        running.send(ParentalEvent.SetPinClicked)
        running.send(ParentalEvent.PinEntered("1234"))
        assertEquals("Enter it again", running.state.pinPrompt?.title)
        running.send(ParentalEvent.PinEntered("9999"))
        assertEquals("The two didn't match. Start again.", running.state.pinPrompt?.message)
        running.send(ParentalEvent.PinEntered("1234"))
        running.send(ParentalEvent.PinEntered("1234"))
        assertEquals("PIN set", running.state.notice)
        assertEquals(null, running.state.pinPrompt)
        assertTrue(accounts.checkPin("1234"))
        assertEquals(listOf("Change PIN", "Add sub account"), running.state.lines.map { it.label })
    }

    @Test
    fun aSubAccountIsMadeStepByStepAndItsLookChanged() = runTest {
        accounts.setPin("1234")
        val running = runPresenter(presenter(), RecordingNavigator())
        running.send(ParentalEvent.AddSubAccountClicked)
        running.send(ParentalEvent.NameDone) // no name yet: stays
        running.send(ParentalEvent.NameChanged("Mia"))
        assertEquals("Mia", running.state.newName)
        running.send(ParentalEvent.NameDone)
        running.send(ParentalEvent.PinEntered("1111"))
        running.send(ParentalEvent.PinEntered("1111"))
        running.send(ParentalEvent.OptionPicked(SubAccountLook.GRID.ordinal))
        running.send(ParentalEvent.OptionPicked(1)) // timed
        running.send(ParentalEvent.OptionPicked(ParentalText.AGES.indexOf(6)))
        assertEquals("Poster grid · Timed · Up to age 6 · OK to change", running.state.lines[1].detail)

        running.send(running.state.lines[1].onOk)
        running.send(ParentalEvent.OptionPicked(0))
        assertEquals(SubAccountLook.GRID.ordinal, running.state.picker?.selected)
        running.send(ParentalEvent.OptionPicked(SubAccountLook.FULL.ordinal))
        assertEquals("Look changed", running.state.notice)
        assertEquals(SubAccountLook.FULL, accounts.subAccounts().single().look)
    }

    @Test
    fun linkingASubAccountsTraktShowsItsCodeUntilCancelled() = runTest {
        accounts.setPin("1234")
        val mia = accounts.addSubAccount("Mia", pin = "1111", maxAge = 6)
        val running = runPresenter(presenter(), RecordingNavigator())
        running.send(ParentalEvent.SubAccountClicked(mia.id))
        running.send(ParentalEvent.OptionPicked(3))
        assertTrue(running.state.traktPanel != null)
        running.send(ParentalEvent.TraktPanelAnswered(retry = false))
        assertEquals(null, running.state.traktPanel)
    }
}
