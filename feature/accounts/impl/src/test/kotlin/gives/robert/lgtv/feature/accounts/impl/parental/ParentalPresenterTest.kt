package gives.robert.lgtv.feature.accounts.impl.parental

import androidx.compose.runtime.Composable
import androidx.compose.ui.semantics.selected
import androidx.navigation3.runtime.NavKey
import gives.robert.lgtv.data.account.impl.DefaultSubAccountRepository
import gives.robert.lgtv.data.account.impl.PinAttempts
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SubAccountLook
import gives.robert.lgtv.sdk.session.look
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.StoredPin
import gives.robert.lgtv.storage.api.StoredSubAccount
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
    private val accounts = DefaultSubAccountRepository(owner, FakeAccountLockStore(), PinAttempts())

    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    private fun presenter() = ParentalPresenter(owner, accounts, FakeTrakt())

    @Test
    fun aPinIsTypedTwiceAndThenSubAccountsCanBeAdded() = runTest {
        val running = runPresenter(presenter(), RecordingNavigator())
        assertEquals(listOf("Set PIN", "Add sub account"), running.state.lines.map { it.label })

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

    @Test
    fun changingThePinAsksForTheCurrentOneFirst() = runTest {
        accounts.setPin("1234")
        val running = runPresenter(presenter(), RecordingNavigator())
        running.send(ParentalEvent.SetPinClicked)
        val asksCurrent = running.state.pinPrompt?.title
        running.send(ParentalEvent.PinEntered("0000"))
        assertEquals(asksCurrent, running.state.pinPrompt?.title)
        assertTrue(accounts.checkPin("1234"))
        running.send(ParentalEvent.PinEntered("1234"))
        running.send(ParentalEvent.PinEntered("5678"))
        running.send(ParentalEvent.PinEntered("5678"))
        assertEquals("PIN set", running.state.notice)
        assertTrue(accounts.checkPin("5678"))
    }

    @Test
    fun aSubAccountIsRemovedOnlyOnceConfirmed() = runTest {
        accounts.setPin("1234")
        val mia = accounts.addSubAccount("Mia", pin = "1111", maxAge = 6)
        val running = runPresenter(presenter(), RecordingNavigator())
        running.send(ParentalEvent.SubAccountClicked(mia.id))
        running.send(ParentalEvent.OptionPicked(4))
        assertEquals("Remove Mia's account?", running.state.picker?.title)
        running.send(ParentalEvent.OptionPicked(0)) // keep it
        assertEquals(null, running.state.picker)
        assertEquals(1, accounts.subAccounts().size)

        running.send(ParentalEvent.SubAccountClicked(mia.id))
        running.send(ParentalEvent.OptionPicked(4))
        running.send(ParentalEvent.OptionPicked(1))
        assertEquals("Account removed", running.state.notice)
        assertTrue(accounts.subAccounts().isEmpty())
        assertEquals(listOf("Change PIN", "Add sub account"), running.state.lines.map { it.label })
    }

    @Test
    fun aSubAccountsTimeAndAgeLimitsAreChanged() = runTest {
        accounts.setPin("1234")
        val mia = accounts.addSubAccount("Mia", pin = "1111", maxAge = 6)
        val running = runPresenter(presenter(), RecordingNavigator())
        running.send(ParentalEvent.SubAccountClicked(mia.id))
        running.send(ParentalEvent.OptionPicked(1))
        running.send(ParentalEvent.OptionPicked(1))
        assertEquals("Time limit on: a time is asked at sign-in", running.state.notice)
        assertTrue(accounts.subAccounts().single().timed)
        running.send(ParentalEvent.SubAccountClicked(mia.id))
        running.send(ParentalEvent.OptionPicked(2))
        running.send(ParentalEvent.OptionPicked(ParentalText.AGES.lastIndex))
        assertEquals("Age limit changed", running.state.notice)
        assertEquals(ParentalText.AGES.last(), accounts.subAccounts().single().maxAge)
    }

    @Test
    fun cancellingForgetsWhatWasTyped() = runTest {
        val running = runPresenter(presenter(), RecordingNavigator())
        running.send(ParentalEvent.SetPinClicked)
        running.send(ParentalEvent.PinEntered("1234"))
        running.send(ParentalEvent.Cancelled)
        assertEquals(null, running.state.pinPrompt)
        running.send(ParentalEvent.PinEntered("1234")) // nothing is asked: ignored
        assertEquals(null, running.state.notice)
        assertEquals(listOf("Set PIN", "Add sub account"), running.state.lines.map { it.label })
    }

    @Test
    fun addingTheFirstSubAccountAsksForTheOwnersPinFirst() = runTest {
        val running = runPresenter(presenter(), RecordingNavigator())
        running.send(ParentalEvent.AddSubAccountClicked)
        assertEquals("First, a PIN for your own profile", running.state.pinPrompt?.title)
        assertEquals("Without it, anyone could switch from a child's profile to yours.", running.state.pinPrompt?.message)
        assertEquals(null, running.state.newName)

        running.send(ParentalEvent.PinEntered("1234"))
        running.send(ParentalEvent.PinEntered("9999"))
        assertEquals("First, a PIN for your own profile", running.state.pinPrompt?.title)
        running.send(ParentalEvent.PinEntered("1234"))
        running.send(ParentalEvent.PinEntered("1234"))

        assertTrue(accounts.checkPin("1234"))
        assertEquals(null, running.state.pinPrompt)
        assertEquals("", running.state.newName)
        assertEquals("Change PIN", running.state.lines.first().label)
    }

    @Test
    fun cancellingTheOwnersPinAddsNothing() = runTest {
        val running = runPresenter(presenter(), RecordingNavigator())
        running.send(ParentalEvent.AddSubAccountClicked)
        running.send(ParentalEvent.PinEntered("1234"))
        running.send(ParentalEvent.Cancelled)

        assertEquals(null, running.state.pinPrompt)
        assertEquals(null, running.state.newName)
        assertTrue(!accounts.hasPin())
        assertTrue(accounts.subAccounts().isEmpty())
    }

    @Test
    fun subAccountsWithoutAnOwnersPinStartByAskingForOne() = runTest {
        val locks = FakeAccountLockStore()
        locks.insertSubAccount(StoredSubAccount("sub-1", den.baseUrl, rob.userId, "Mia", 6, StoredPin("aa", "bb"), createdAtMillis = 0, lastUsedAtMillis = 0))
        val running = runPresenter(ParentalPresenter(owner, DefaultSubAccountRepository(owner, locks, PinAttempts()), FakeTrakt()), RecordingNavigator())

        assertEquals("First, a PIN for your own profile", running.state.pinPrompt?.title)
        running.send(ParentalEvent.PinEntered("1234"))
        running.send(ParentalEvent.PinEntered("1234"))
        assertEquals("PIN set", running.state.notice)
        assertEquals(null, running.state.newName)
    }

    @Test
    fun anAnswerRunsThePresenterOnceAndNothingAfterwards() = runTest {
        var runs = 0
        val parental = presenter()
        val counted = object : Presenter<ParentalEvent, ParentalState> {
            @Composable
            override fun present(key: NavKey?, navigator: Navigator): Screen<ParentalState, ParentalEvent> {
                runs++
                return parental.present(key, navigator)
            }
        }
        val running = runPresenter(counted, RecordingNavigator())
        val answers = listOf(ParentalEvent.SetPinClicked, ParentalEvent.PinEntered("1234"), ParentalEvent.PinEntered("1234"), ParentalEvent.PinEntered("7"))
        val runsPerAnswer = answers.map { event ->
            val before = runs
            running.send(event)
            runs - before
        }
        assertEquals("PIN set", running.state.notice)
        assertEquals(listOf(1, 1, 1, 0), runsPerAnswer) // the last one isn't asked for
        val settled = runs
        testScheduler.advanceTimeBy(10_000)
        testScheduler.runCurrent()
        assertEquals("runs on its own", settled, runs)
    }
}
