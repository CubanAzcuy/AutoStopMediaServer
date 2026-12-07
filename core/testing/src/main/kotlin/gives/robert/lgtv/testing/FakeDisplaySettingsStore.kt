package gives.robert.lgtv.testing

import gives.robert.lgtv.storage.api.DisplaySettingsStore
import kotlinx.coroutines.flow.MutableStateFlow

/** [DisplaySettingsStore] in memory. */
class FakeDisplaySettingsStore(loadingStyle: String? = null) : DisplaySettingsStore {
    override val loadingStyle = MutableStateFlow(loadingStyle)

    override suspend fun setLoadingStyle(code: String) {
        loadingStyle.value = code
    }
}
