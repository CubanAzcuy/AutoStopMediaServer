import CoreStorageApi
import SdkApi

/// Who's signed in, where: the server's `kind` and `serverName`, and the server `session` (address,
/// token, user). The server sign-in is always a saved user's (the owner's); a sub account's session
/// uses its parent's:
/// - `owner`: the saved user themself. The full app; manages their PIN and sub accounts.
/// - `subAccount`: a sub account under that user: its own favourites and picks, and, with an age
///   limit, only titles up to it in a simpler app.
public enum AccountSession: Equatable, Sendable {
    case owner(PrimaryAccountOwner)
    case subAccount(SubAccountSession)

    public var primary: PrimaryAccountOwner {
        switch self {
            case .owner(let owner): owner
            case .subAccount(let sub): sub.owner
        }
    }

    public var kind: ServerKind { primary.kind }
    public var serverName: String { primary.serverName }
    public var session: Session { primary.session }
    public var baseUrl: String { session.baseUrl }
    public var user: UserProfile? { session.user }

    /// Whose favourites and picks on this device: the user's id, or 'sub:<id>' for a sub account.
    public var accountId: String {
        switch self {
            case .owner(let owner): owner.session.user?.id ?? ""
            case .subAccount(let sub): SubAccountSession.accountIdOf(sub.subAccount.id)
        }
    }

    /// The name to show for who's signed in.
    public var displayName: String {
        switch self {
            case .owner(let owner): owner.session.user?.name ?? ""
            case .subAccount(let sub): sub.subAccount.name
        }
    }

    private var subProfile: SubProfile? {
        if case .subAccount(let sub) = self { sub.subAccount } else { nil }
    }

    /// The age titles are limited to: a sub account's, if it has one; nil: no limit.
    public var ageLimit: Int? { subProfile?.maxAge }

    /// How the app looks for this account: the full app for the owner.
    public var look: SubAccountLook { subProfile?.look ?? .full }

    /// The simpler app (no tabs or settings): a sub account with the simple or grid look.
    public var isSimpleApp: Bool { look != .full }

    /// The poster grid look.
    public var isGrid: Bool { look == .grid }

    /// A timed sub account's time for this sign-in; nil for every other account.
    public var timeAllowance: Duration? { subProfile.flatMap { $0.timed ? $0.allowance : nil } }
}

/// The saved user who signed in, as themself.
public struct PrimaryAccountOwner: Equatable, Sendable {
    public var kind: ServerKind
    public var serverName: String
    public var session: Session

    public init(kind: ServerKind, serverName: String, session: Session) {
        self.kind = kind
        self.serverName = serverName
        self.session = session
    }

    /// The session for a saved `user` on a saved `server`, ready to start without signing in again.
    public init(server: SavedServer, user: SavedUser) {
        self.init(
            kind: server.kind,
            serverName: server.name,
            session: Session(
                baseUrl: server.baseUrl,
                accessToken: user.accessToken,
                user: UserProfile(
                    id: user.userId,
                    name: user.userName,
                    requiresPin: false,
                    imageUrl: user.imageUrl,
                ),
            ),
        )
    }
}

/// A sub account, signed in through its parent (`owner`): who, and up to what age
/// (`SubProfile.maxAge`; nil: all).
public struct SubAccountSession: Equatable, Sendable {
    public var owner: PrimaryAccountOwner
    public var subAccount: SubProfile

    public init(owner: PrimaryAccountOwner, subAccount: SubProfile) {
        self.owner = owner
        self.subAccount = subAccount
    }

    /// A sub account's `AccountSession.accountId`, from its own id: 'sub:<id>'.
    public static func accountIdOf(_ subAccountId: String) -> String { "sub:\(subAccountId)" }
}

/// A sub account, as the session knows it: who, the age titles are shown up to (`maxAge`; nil:
/// all), its `look`, whether it has a time limit (`timed`) and, when it has, the time picked at
/// sign-in (`allowance`).
public struct SubProfile: Equatable, Sendable {
    public var id: String
    public var name: String
    public var maxAge: Int?
    public var look: SubAccountLook
    public var timed: Bool
    public var allowance: Duration?

    public init(
        id: String,
        name: String,
        maxAge: Int?,
        look: SubAccountLook = .simple,
        timed: Bool = false,
        allowance: Duration? = nil,
    ) {
        self.id = id
        self.name = name
        self.maxAge = maxAge
        self.look = look
        self.timed = timed
        self.allowance = allowance
    }
}

/// Everything for one signed-in user: it lives from sign-in (or picking a saved user) until
/// sign-out, switching user, or the server rejecting the token; then it's thrown away with
/// everything in it. Put anything that belongs to the signed-in user here. Made only by
/// `SignInManager`; two are equal only when they are the same one.
public final class SessionGraph: Equatable, Sendable {
    public let active: AccountSession

    /// The server's titles, as this user. It asks only up to one rating step above an age limit:
    /// the exact age filter is data/library's.
    public let library: any LibraryApi

    /// Everything running for this session; cancelled when it ends.
    public let sessionScope = SessionCoroutineScope()

    public let searchQuery = SearchQuery()

    public init(active: AccountSession, library: any LibraryApi) {
        self.active = active
        self.library = library
    }

    public static func == (left: SessionGraph, right: SessionGraph) -> Bool { left === right }
}
