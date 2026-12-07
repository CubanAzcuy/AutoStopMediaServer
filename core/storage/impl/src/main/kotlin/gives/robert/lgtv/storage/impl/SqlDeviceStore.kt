package gives.robert.lgtv.storage.impl

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.storage.api.DeviceStore
import gives.robert.lgtv.storage.db.LookingGlassDatabase
import kotlin.time.Clock

/** [DeviceStore] on the app's SQLite database (Device.sq). */
@ContributesBinding(AppScope::class)
@Inject
class SqlDeviceStore(
    private val database: LookingGlassDatabase,
    private val clock: Clock = Clock.System,
) : DeviceStore {

    override fun deviceId(): String? = database.deviceQueries.selectDeviceId().executeAsOneOrNull()

    override fun saveDeviceId(id: String) {
        database.deviceQueries.insertDeviceId(id, clock.now().toEpochMilliseconds())
    }
}
