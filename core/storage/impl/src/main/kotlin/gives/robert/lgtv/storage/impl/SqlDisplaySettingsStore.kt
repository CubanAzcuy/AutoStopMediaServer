package gives.robert.lgtv.storage.impl

import app.cash.sqldelight.coroutines.asFlow
import app.cash.sqldelight.coroutines.mapToOneOrNull
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.storage.api.DisplaySettingsStore
import gives.robert.lgtv.storage.db.LookingGlassDatabase
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.withContext

/** [DisplaySettingsStore] on the app's SQLite database (DisplaySetting.sq). */
@ContributesBinding(AppScope::class)
@Inject
class SqlDisplaySettingsStore(private val database: LookingGlassDatabase) : DisplaySettingsStore {

    override val loadingStyle: Flow<String?> =
        database.displaySettingQueries.selectLoadingStyle().asFlow().mapToOneOrNull(Dispatchers.IO)

    override suspend fun setLoadingStyle(code: String) {
        withContext(Dispatchers.IO) { database.displaySettingQueries.saveLoadingStyle(code) }
    }
}
