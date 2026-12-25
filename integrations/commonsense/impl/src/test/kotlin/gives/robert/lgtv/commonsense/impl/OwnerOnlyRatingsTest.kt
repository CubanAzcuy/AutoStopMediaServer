package gives.robert.lgtv.commonsense.impl

import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.sdk.session.SubProfile
import gives.robert.lgtv.testing.FakeCatalogStore
import gives.robert.lgtv.testing.TestSession
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class OwnerOnlyRatingsTest {
    private val owner = TestSession as PrimaryAccountOwner

    @Test
    fun onlyTheOwnerSetsAges() = runTest {
        val catalog = FakeCatalogStore()
        val child = SubAccountSession(owner, SubProfile("sub-1", "Sam", maxAge = 8))

        DefaultCommonSenseRatings(child, catalog).setOwnAge("m1", 3)
        assertTrue(catalog.ownAges.value.isEmpty())

        DefaultCommonSenseRatings(owner, catalog).setOwnAge("m1", 13)
        assertEquals(13, catalog.ownAges.value[owner.baseUrl to "m1"])

        DefaultCommonSenseRatings(child, catalog).setOwnAge("m1", null)
        assertEquals(13, catalog.ownAges.value[owner.baseUrl to "m1"])
    }
}
