package gives.robert.lgtv.storage.impl

import android.app.Application
import androidx.sqlite.db.SupportSQLiteDatabase
import app.cash.sqldelight.ColumnAdapter
import app.cash.sqldelight.db.SqlDriver
import app.cash.sqldelight.driver.android.AndroidSqliteDriver
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesTo
import dev.zacsweers.metro.Provides
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.storage.api.ServerStore
import gives.robert.lgtv.storage.db.LookingGlassDatabase
import gives.robert.lgtv.storage.db.Saved_server

/**
 * Puts the database in the app graph: one SQLite file ([DATABASE_NAME]) and one [LookingGlassDatabase]
 * for the whole process. Inject a store (e.g. [ServerStore]) rather than the database itself.
 */
@ContributesTo(AppScope::class)
interface StorageProviders {

    @Provides
    @SingleIn(AppScope::class)
    fun provideSqlDriver(application: Application): SqlDriver = AndroidSqliteDriver(
        schema = LookingGlassDatabase.Schema,
        context = application,
        name = DATABASE_NAME,
        // Creates the file on first use and runs the .sqm migrations when the version goes up.
        callback = object : AndroidSqliteDriver.Callback(LookingGlassDatabase.Schema) {
            // SQLite ignores REFERENCES / ON DELETE CASCADE unless each connection turns them on.
            override fun onOpen(db: SupportSQLiteDatabase) {
                db.setForeignKeyConstraintsEnabled(true)
            }
        },
    )

    @Provides
    @SingleIn(AppScope::class)
    fun provideDatabase(driver: SqlDriver): LookingGlassDatabase = createDatabase(driver)

    companion object {
        const val DATABASE_NAME = "looking_glass.db"
    }
}

/** The database with its column adapters. Tests call this with an in-memory driver. */
fun createDatabase(driver: SqlDriver): LookingGlassDatabase =
    LookingGlassDatabase(driver, saved_serverAdapter = Saved_server.Adapter(kindAdapter = ServerKindAdapter))

/**
 * Stores [ServerKind] as a fixed number. Not the enum's ordinal: reordering or adding kinds must
 * never change what's already saved. Give a new kind the next unused code.
 */
object ServerKindAdapter : ColumnAdapter<ServerKind, Long> {
    override fun decode(databaseValue: Long): ServerKind = when (databaseValue) {
        0L -> ServerKind.JELLYFIN
        1L -> ServerKind.PLEX
        else -> error("Unknown server kind code $databaseValue")
    }

    override fun encode(value: ServerKind): Long = when (value) {
        ServerKind.JELLYFIN -> 0L
        ServerKind.PLEX -> 1L
    }
}
