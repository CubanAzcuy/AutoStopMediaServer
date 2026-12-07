package gives.robert.lgtv.data.account.impl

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

    @Test
    fun theOwnersPinIsHashedAndChecked() = runTest {
        val locks = FakeAccountLockStore()
        val accounts = DefaultSubAccountRepository(owner, locks)
        assertTrue("no PIN: anything goes", accounts.checkPin("0000"))
        accounts.setPin("1234")
        assertTrue(accounts.hasPin())
        assertNotEquals("never kept as typed", "1234", locks.pin("http://den", "u1")?.hash)
        assertTrue(accounts.checkPin("1234"))
        assertFalse(accounts.checkPin("4321"))
    }

    @Test
    fun subAccountsNeedTheOwnersPinAndCanBeAllAges() = runTest {
        val accounts = DefaultSubAccountRepository(owner, FakeAccountLockStore())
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
        DefaultSubAccountRepository(owner, locks).setPin("1234")
        val asMia = DefaultSubAccountRepository(SubAccountSession(owner, SubProfile("sub-1", "Mia", 6)), locks)
        assertFalse(asMia.canManage)
        assertTrue(runCatching { asMia.setPin("0000") }.isFailure)
        assertTrue(asMia.subAccounts().isEmpty())
    }

    @Test
    fun signingInChecksTheRightPin() = runTest {
        val locks = FakeAccountLockStore()
        val owners = DefaultSubAccountRepository(owner, locks)
        owners.setPin("1234")
        val mia = owners.addSubAccount("Mia", pin = "1111", maxAge = null)
        val signInManager = FakeSignInManager()
        val repository = DefaultAccountRepository(FakeServerStore(listOf(den), listOf(rob)), locks, signInManager)

        assertEquals(SignInResult.PinNeeded, repository.signIn(den, rob, subAccount = null, pin = null))
        assertEquals(SignInResult.WrongPin, repository.signIn(den, rob, mia, pin = "1234"))
        assertEquals(SignInResult.SignedIn, repository.signIn(den, rob, mia, pin = "1111"))
        val session = signInManager.started.single() as SubAccountSession
        assertEquals("sub:${mia.id}", session.accountId)
        assertEquals(null, session.subAccount.maxAge)
    }
}
