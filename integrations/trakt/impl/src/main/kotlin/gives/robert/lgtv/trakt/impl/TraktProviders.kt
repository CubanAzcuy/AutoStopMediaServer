package gives.robert.lgtv.trakt.impl

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesTo
import dev.zacsweers.metro.Provides
import dev.zacsweers.metro.SingleIn
import io.ktor.client.HttpClient

/** The app's [TraktApi], with this build's Trakt API app (local.properties trakt.clientId / trakt.clientSecret). */
@ContributesTo(AppScope::class)
interface TraktProviders {
    @Provides
    @SingleIn(AppScope::class)
    fun trakt(http: HttpClient): TraktApi = TraktClient(BuildConfig.TRAKT_CLIENT_ID, BuildConfig.TRAKT_CLIENT_SECRET, http)
}
