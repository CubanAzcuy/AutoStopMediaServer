package gives.robert.lgtv.sdk.session

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesTo
import dev.zacsweers.metro.GraphExtension
import dev.zacsweers.metro.Provides
import gives.robert.lgtv.presenter.PresenterFactory
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.api.user.UserApi
import gives.robert.lgtv.sdk.api.user.UserProfile
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import kotlin.time.Duration
import kotlinx.coroutines.CoroutineScope

/**
 * The scope of one signed-in user. A [SessionGraph] lives from sign-in (or picking a saved user)
 * until sign-out, switching user, or the server rejecting the token; then it's thrown away with
 * everything in it.
 *
 * Put anything that belongs to the signed-in user here, so it's shared while they're signed in and
 * gone when they aren't:
 * ```
 * @SingleIn(SessionScope::class)
 * @Inject
 * class WatchState(private val active: AccountSession) { … }
 * ```
 * Presenters for screens inside Main contribute here too (they inject data/library's LibraryRepository, and [AccountSession] for who's signed in):
 * ```
 * @ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
 * ```
 */
abstract class SessionScope private constructor()

/**
 * Who's signed in, where: the server's [kind] and [serverName], and the server [session]
 * (address, token, user). The server sign-in is always a saved user's (the owner's); a
 * [SubAccountSession] uses its parent's. Check which with `is`:
 * - [PrimaryAccountOwner]: the saved user themself. The full app; manages their PIN and sub accounts.
 * - [SubAccountSession]: a sub account under that user: its own favourites and picks, and, with an
 *   age limit, only titles up to it in a simpler app (Home only).
 */
sealed interface AccountSession {
    val kind: ServerKind
    val serverName: String
    val session: Session
    val baseUrl: String get() = session.baseUrl
    val user: UserProfile? get() = session.user

    /** Whose favourites and picks on this TV: the user's id, or 'sub:<id>' for a sub account. */
    val accountId: String

    /** The name to show for who's signed in. */
    val displayName: String
}

/** The saved user who signed in, as themself. */
data class PrimaryAccountOwner(
    override val kind: ServerKind,
    override val serverName: String,
    override val session: Session,
) : AccountSession {
    override val accountId: String get() = session.user?.id.orEmpty()
    override val displayName: String get() = session.user?.name.orEmpty()
}

/** A sub account, signed in through its parent ([owner]): who, and up to what age ([SubProfile.maxAge]; null: all). */
data class SubAccountSession(val owner: PrimaryAccountOwner, val subAccount: SubProfile) : AccountSession {
    override val kind: ServerKind get() = owner.kind
    override val serverName: String get() = owner.serverName
    override val session: Session get() = owner.session
    override val accountId: String get() = accountIdOf(subAccount.id)
    override val displayName: String get() = subAccount.name

    companion object {
        /** A sub account's [AccountSession.accountId], from its own id: 'sub:<id>'. */
        fun accountIdOf(subAccountId: String): String = "sub:$subAccountId"
    }
}

/** How a sub account's app looks (its time limit is separate: [SubProfile.timed]). */
enum class SubAccountLook {
    /** The whole app (tabs, search, details); its age limit still filters everything. */
    FULL,

    /** Its own Home (rows) only, and the overview page. */
    SIMPLE,

    /** A grid of posters: OK plays, and a search that lists episodes to play. */
    GRID,
}

/**
 * A sub account, as the session knows it: who, the age titles are shown up to ([maxAge]; null:
 * all), its [look], whether it has a time limit ([timed]) and, when it has, the time picked at
 * sign-in ([allowance]).
 */
data class SubProfile(
    val id: String,
    val name: String,
    val maxAge: Int?,
    val look: SubAccountLook = SubAccountLook.SIMPLE,
    val timed: Boolean = false,
    val allowance: Duration? = null,
)

/** The age titles are limited to: a sub account's, if it has one; null: no limit. */
val AccountSession.ageLimit: Int? get() = (this as? SubAccountSession)?.subAccount?.maxAge

/** How the app looks for this account: the full app for the owner. */
val AccountSession.look: SubAccountLook get() = (this as? SubAccountSession)?.subAccount?.look ?: SubAccountLook.FULL

/** The simpler app (no tabs or settings): a sub account with the simple or grid look. */
val AccountSession.isSimpleApp: Boolean get() = look != SubAccountLook.FULL

/** The poster grid look. */
val AccountSession.isGrid: Boolean get() = look == SubAccountLook.GRID

/** A timed sub account's time for this sign-in; null for every other account. */
val AccountSession.timeAllowance: Duration? get() = (this as? SubAccountSession)?.subAccount?.takeIf { it.timed }?.allowance

/** The session for a saved [user] on a saved [server], ready to start without signing in again. */
fun PrimaryAccountOwner(server: SavedServer, user: SavedUser): PrimaryAccountOwner = PrimaryAccountOwner(
    kind = server.kind,
    serverName = server.name,
    session = Session(
        baseUrl = server.baseUrl,
        accessToken = user.accessToken,
        user = UserProfile(
            id = user.userId,
            name = user.userName,
            requiresPin = false,
            imageUrl = user.imageUrl
        ),
    ),
)

/**
 * Everything for one signed-in user. Made by [SignInManager.signIn]; children of the app graph, so
 * app-wide things (the store, the SDK factory) are available inside it too.
 */
@GraphExtension(SessionScope::class)
interface SessionGraph {
    val active: AccountSession

    /** The signed-in user and the server's other profiles, bound to this session. */
    val users: UserApi

    /** Makes the presenters contributed to [SessionScope] (the screens inside Main). */
    val presenterFactory: PresenterFactory

    /** Everything running for this session; cancelled when it ends (see [SessionCoroutineScope]). */
    @SessionCoroutineScope
    val sessionScope: CoroutineScope

    @ContributesTo(AppScope::class)
    @GraphExtension.Factory
    fun interface Factory {
        fun createSessionGraph(@Provides active: AccountSession): SessionGraph
    }
}
