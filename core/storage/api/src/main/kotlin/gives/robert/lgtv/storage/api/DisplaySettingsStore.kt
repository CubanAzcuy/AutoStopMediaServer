package gives.robert.lgtv.storage.api

import kotlinx.coroutines.flow.Flow

/** How this TV draws things, picked in Settings: plain codes, one row. */
interface DisplaySettingsStore {
    /** The loading board's look code ("flip", "led"), or null when never picked. */
    val loadingStyle: Flow<String?>

    suspend fun setLoadingStyle(code: String)
}
