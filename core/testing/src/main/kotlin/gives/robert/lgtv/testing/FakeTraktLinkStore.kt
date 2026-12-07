package gives.robert.lgtv.testing

import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.StoredTraktLink
import gives.robert.lgtv.storage.api.TraktLinkStore
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.map

/** The one [TraktLinkStore] for tests: the links, by account, in [links]. */
class FakeTraktLinkStore : TraktLinkStore {
    val links = MutableStateFlow<Map<AccountKey, StoredTraktLink>>(emptyMap())

    override fun link(account: AccountKey): Flow<StoredTraktLink?> = links.map { saved -> saved[account] }

    override suspend fun save(account: AccountKey, link: StoredTraktLink) {
        links.value += account to link
    }

    override suspend fun remove(account: AccountKey) {
        links.value -= account
    }
}
