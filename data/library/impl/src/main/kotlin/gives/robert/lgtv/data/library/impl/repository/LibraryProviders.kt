package gives.robert.lgtv.data.library.impl.repository

import dev.zacsweers.metro.ContributesTo
import dev.zacsweers.metro.Provides
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.coroutines.AppDispatchers
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.impl.clock.DefaultWatchClock
import gives.robert.lgtv.data.library.impl.rules.AgeRule
import gives.robert.lgtv.data.library.impl.rules.SavedCatalog
import gives.robert.lgtv.data.library.impl.rules.TimeRule
import gives.robert.lgtv.data.library.impl.watching.LocalWatching
import gives.robert.lgtv.data.library.impl.watching.ServerWatching
import gives.robert.lgtv.data.library.impl.watching.TraktStep
import gives.robert.lgtv.sdk.api.library.RatingCeiling
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.MediaApis
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SessionCoroutineScope
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.sdk.session.ageLimit
import gives.robert.lgtv.storage.api.AccountItemStore
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.CatalogStore
import gives.robert.lgtv.storage.api.LibraryOwner
import gives.robert.lgtv.trakt.api.TraktSync
import kotlinx.coroutines.CoroutineScope

/**
 * The session's [LibraryRepository], over the server's LibraryApi (made here and handed to
 * nothing else; a 401 from any call ends the session). Every account gets the same rules; what
 * differs is settings: the age limit (or none), the time (or none), whose watching (the server's
 * for the owner, this TV's for a sub account), whether it's linked to Trakt, and whether its lists
 * are saved (the owner's).
 */
@ContributesTo(SessionScope::class)
interface LibraryProviders {

    @Provides
    @SingleIn(SessionScope::class)
    fun repository(
        active: AccountSession,
        apis: MediaApis,
        signInManager: SignInManager,
        catalog: CatalogStore,
        items: AccountItemStore,
        clock: DefaultWatchClock,
        trakt: TraktSync,
        @SessionCoroutineScope sessionScope: CoroutineScope,
        dispatchers: AppDispatchers,
    ): LibraryRepository {
        val ageLimit = active.ageLimit
        val server = apis.library(
            kind = active.kind,
            session = { active.session },
            onUnauthorized = { signInManager.rejected(active) },
            ceiling = ageLimit?.let(RatingCeiling::forAge),
        )
        // The ages and lengths come from the owner's saved library (a sub account's is its parent's).
        val owner = LibraryOwner(active.baseUrl, active.user?.id.orEmpty())
        val account = AccountKey(active.baseUrl, active.accountId)
        val saved = SavedCatalog(catalog, owner, sessionScope, dispatchers.io)
        return DefaultLibraryRepository(
            server = server,
            age = AgeRule(saved, ageLimit),
            time = TimeRule(clock, saved),
            // A sub account signs in as its parent: its watching is its own, on this TV.
            watching = if (active is SubAccountSession) LocalWatching(items, account) else ServerWatching(server),
            trakt = TraktStep(trakt, account, server),
            clock = clock,
            // Links out of the app would slip past every limit: only the owner gets them.
            outsideLinks = active !is SubAccountSession,
            items = items,
            account = account,
            catalogSaver = CatalogSaver(catalog, owner).takeIf { active is PrimaryAccountOwner && active.user != null },
            sessionScope = sessionScope,
            io = dispatchers.io,
        )
    }
}
