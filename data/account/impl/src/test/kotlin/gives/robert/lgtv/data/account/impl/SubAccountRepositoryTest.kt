package gives.robert.lgtv.data.account.impl

import gives.robert.lgtv.data.account.api.ParentPinCheck
import gives.robert.lgtv.data.account.api.SignInResult
import gives.robert.lgtv.data.account.api.SubAccount
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.sdk.session.SubProfile
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.testing.FakeAccountLockStore
import gives.robert.lgtv.testing.FakeServerStore
import gives.robert.lgtv.testing.FakeSignInManager
import kotlin.time.Duration.Companion.seconds
import kotlin.time.TestTimeSource
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SubAccountRepositoryTest {
    private val den = SavedServer("http://den", ServerKind.JELLYFIN, "Den", addedAtMillis = 0, lastUsedAtMillis = 0)
    private val rob = SavedUser("http://den", "u1", "Rob", imageUrl = null, accessToken = "token-1", lastUsedAtMillis = 0)
    private val owner = PrimaryAccountOwner(den, rob)
    private val attic = SavedServer("http://attic", ServerKind.PLEX, "Attic", addedAtMillis = 0, lastUsedAtMillis = 0)
    private val ana = SavedUser("http://attic", "u2", "Ana", imageUrl = null, accessToken = "token-2", lastUsedAtMillis = 0)

    @Test
    fun theOwnersPinIsHashedAndChecked() = runTest {
        val locks = FakeAccountLockStore()
        val accounts = DefaultSubAccountRepository(owner, locks, PinAttempts())
        assertTrue("no PIN: anything goes", accounts.checkPin("0000"))
        accounts.setPin("1234")
        assertTrue(accounts.hasPin())
        assertNotEquals("never kept as typed", "1234", locks.pin("http://den", "u1")?.hash)
        assertTrue(accounts.checkPin("1234"))
        assertFalse(accounts.checkPin("4321"))
    }

    @Test
    fun subAccountsNeedTheOwnersPinAndCanBeAllAges() = runTest {
        val accounts = DefaultSubAccountRepository(owner, FakeAccountLockStore(), PinAttempts())
        assertTrue(runCatching { accounts.addSubAccount("Mia", pin = "1111", maxAge = 6) }.isFailure)
        accounts.setPin("1234")
        val mia = accounts.addSubAccount("Mia", pin = "1111", maxAge = 6)
        val sam = accounts.addSubAccount("Sam", pin = "2222", maxAge = null)
        accounts.setMaxAge(mia.id, 10)
        assertEquals(listOf(SubAccount(mia.id, "Mia", 10), SubAccount(sam.id, "Sam", null)), accounts.subAccounts())
    }

    @Test
    fun aSubAccountsSessionCantManageAnything() = runTest {
        val locks = FakeAccountLockStore()
        DefaultSubAccountRepository(owner, locks, PinAttempts()).setPin("1234")
        val asMia = DefaultSubAccountRepository(SubAccountSession(owner, SubProfile("sub-1", "Mia", 6)), locks, PinAttempts())
        assertFalse(asMia.canManage)
        assertTrue(runCatching { asMia.setPin("0000") }.isFailure)
        assertTrue(asMia.subAccounts().isEmpty())
    }

    @Test
    fun signingInChecksTheRightPin() = runTest {
        val locks = FakeAccountLockStore()
        val owners = DefaultSubAccountRepository(owner, locks, PinAttempts())
        owners.setPin("1234")
        val mia = owners.addSubAccount("Mia", pin = "1111", maxAge = null)
        val signInManager = FakeSignInManager()
        val repository = DefaultAccountRepository(FakeServerStore(listOf(den), listOf(rob)), locks, signInManager, PinAttempts())

        assertEquals(SignInResult.PinNeeded, repository.signIn(den, rob, subAccount = null, pin = null))
        assertEquals(SignInResult.WrongPin, repository.signIn(den, rob, mia, pin = "1234"))
        assertEquals(SignInResult.SignedIn, repository.signIn(den, rob, mia, pin = "1111"))
        val session = signInManager.started.single() as SubAccountSession
        assertEquals("sub:${mia.id}", session.accountId)
        assertEquals(null, session.subAccount.maxAge)
    }

    @Test
    fun onceThereAreChildProfilesAUserWithNoPinNeedsAParentsPin() = runTest {
        val locks = FakeAccountLockStore()
        val signInManager = FakeSignInManager()
        val store = FakeServerStore(listOf(den, attic), listOf(rob, ana))
        val repository = DefaultAccountRepository(store, locks, signInManager, PinAttempts())
        assertEquals("no child profiles: none needed", ParentPinCheck.Passed, repository.checkParentPin(pin = null))
        val owners = DefaultSubAccountRepository(owner, locks, PinAttempts())
        owners.setPin("1234")
        owners.addSubAccount("Mia", pin = "1111", maxAge = 6)

        assertEquals(ParentPinCheck.Needed, repository.checkParentPin(pin = null))
        assertEquals(ParentPinCheck.Wrong, repository.checkParentPin("1111"))
        assertEquals(ParentPinCheck.Passed, repository.checkParentPin("1234"))
        // Ana, on another server.
        assertEquals(SignInResult.ParentPinNeeded, repository.signIn(attic, ana, subAccount = null, pin = null))
        assertEquals(SignInResult.WrongPin, repository.signIn(attic, ana, subAccount = null, pin = "1111"))
        assertTrue(signInManager.started.isEmpty())
        assertEquals(SignInResult.SignedIn, repository.signIn(attic, ana, subAccount = null, pin = "1234"))
        assertEquals("u2", signInManager.started.single().accountId)
    }

    @Test
    fun wrongParentPinsLockOut() = runTest {
        val locks = FakeAccountLockStore()
        val owners = DefaultSubAccountRepository(owner, locks, PinAttempts())
        owners.setPin("1234")
        owners.addSubAccount("Mia", pin = "1111", maxAge = 6)
        val signInManager = FakeSignInManager()
        val repository = DefaultAccountRepository(FakeServerStore(listOf(den, attic), listOf(rob, ana)), locks, signInManager, PinAttempts(TestTimeSource()))

        repeat(4) { assertEquals(SignInResult.WrongPin, repository.signIn(attic, ana, subAccount = null, pin = "0000")) }
        assertEquals(SignInResult.LockedOut(30.seconds), repository.signIn(attic, ana, subAccount = null, pin = "0000"))
        assertEquals(SignInResult.LockedOut(30.seconds), repository.signIn(attic, ana, subAccount = null, pin = "1234"))
        assertTrue(signInManager.started.isEmpty())
    }
}
