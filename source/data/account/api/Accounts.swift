import CoreStorageApi
import SdkApi

/// A sub account under a saved user: its own PIN, titles up to `maxAge` (nil: all ages), its
/// `look`, and whether it has a time limit (`timed`: a time is picked at each sign-in).
public struct SubAccount: Hashable, Sendable {
    public var id: String
    public var name: String
    public var maxAge: Int?
    public var look: SubAccountLook
    public var timed: Bool

    public init(
        id: String,
        name: String,
        maxAge: Int?,
        look: SubAccountLook = .simple,
        timed: Bool = false,
    ) {
        self.id = id
        self.name = name
        self.maxAge = maxAge
        self.look = look
        self.timed = timed
    }
}

/// A saved user: whether signing in asks for a PIN (`hasPin`), and their sub accounts.
public struct UserAccount: Hashable, Sendable {
    public var user: SavedUser
    public var hasPin: Bool
    public var subAccounts: [SubAccount]

    public init(user: SavedUser, hasPin: Bool, subAccounts: [SubAccount]) {
        self.user = user
        self.hasPin = hasPin
        self.subAccounts = subAccounts
    }
}

/// A saved server and its saved users (none: nobody's signed in there yet).
public struct ServerAccounts: Hashable, Sendable {
    public var server: SavedServer
    public var users: [UserAccount]

    public init(server: SavedServer, users: [UserAccount]) {
        self.server = server
        self.users = users
    }
}

/// How a sign-in went.
public enum SignInResult: Hashable, Sendable {
    case signedIn

    /// The account has a PIN and none was given: ask for it.
    case pinNeeded

    case wrongPin

    /// Too many wrong PINs in a row: this account takes no PIN, right or wrong, for `wait`.
    case lockedOut(wait: Duration)

    /// A timed sub account, PIN right: ask how long, then sign in with it.
    case timeNeeded

    /// A user with no PIN, on a TV with child profiles: ask for a parent's PIN, then sign in with
    /// it.
    case parentPinNeeded
}

/// Whether what only a parent may do can go on. Once any saved user has a sub account, this TV has
/// child profiles, and a parent's PIN is the PIN of any saved user who has sub accounts.
public enum ParentPinCheck: Hashable, Sendable {
    /// It's a parent's PIN, or this TV has no child profiles and none is needed.
    case passed

    /// This TV has child profiles and no PIN was given.
    case needed

    case wrong

    /// Too many wrong PINs in a row: none is taken for `wait`.
    case lockedOut(wait: Duration)
}

/// Every account saved on this TV, and signing in to one: a saved user, or one of their sub
/// accounts. App-wide (before anyone's signed in).
public protocol AccountRepository: Sendable {
    /// Every saved server in saved order, its users, and each user's sub accounts.
    func accounts() async throws -> [ServerAccounts]

    /// Signs in as `user` on `server`, or as their `subAccount`, with the saved token (the server
    /// isn't asked). A user with a PIN, and every sub account, needs the right `pin`; a timed sub
    /// account also needs the time it may watch for (`allowance`). While this TV has child
    /// profiles, a user with no PIN needs a parent's `pin` (`SignInResult.parentPinNeeded`).
    func signIn(
        server: SavedServer,
        user: SavedUser,
        subAccount: SubAccount?,
        pin: String?,
        allowance: Duration?,
    ) async throws -> SignInResult

    /// Checks `pin` as a parent's, before something a child mustn't do (adding a server, or signing
    /// in as `signingInAs`, who has no PIN). Wrong tries are counted and locked out like any PIN's:
    /// against `signingInAs` when given.
    func checkParentPin(_ pin: String?, signingInAs: SavedUser?) async throws -> ParentPinCheck
}

extension AccountRepository {
    /// Without a time: for everyone but a timed sub account.
    public func signIn(server: SavedServer, user: SavedUser, subAccount: SubAccount?, pin: String?)
        async throws -> SignInResult
    {
        try await signIn(
            server: server,
            user: user,
            subAccount: subAccount,
            pin: pin,
            allowance: nil,
        )
    }

    /// A parent's PIN for something that isn't a sign-in.
    public func checkParentPin(_ pin: String?) async throws -> ParentPinCheck {
        try await checkParentPin(pin, signingInAs: nil)
    }
}

/// What `SubAccountRepository` refuses.
public enum SubAccountError: Error, Hashable, Sendable {
    /// Only the primary account owner manages PINs and sub accounts.
    case notOwner
    /// The owner needs a PIN first.
    case ownerNeedsPin
    /// A PIN is 4 digits.
    case invalidPin
    /// A sub account needs a name.
    case missingName
    /// Not this owner's sub account.
    case notOwnersSubAccount
}

/// The signed-in owner's PIN and sub accounts: the server and user come from the session, so only
/// what was typed is passed. Only the primary account owner manages these (`canManage`); in a sub
/// account's session every change fails (`SubAccountError.notOwner`).
public protocol SubAccountRepository: Sendable {
    var canManage: Bool { get }

    func hasPin() async throws -> Bool

    /// Whether `pin` is the owner's (true when they have none). False while `pinLockedFor` says to
    /// wait.
    func checkPin(_ pin: String) async throws -> Bool

    /// How long the owner's PIN isn't taken, after too many wrong tries; nil: it's taken now.
    func pinLockedFor() -> Duration?

    /// Sets or changes the owner's PIN (4 digits).
    func setPin(_ pin: String) async throws

    /// Oldest first.
    func subAccounts() async throws -> [SubAccount]

    /// A new sub account with its own `pin`, showing titles up to `maxAge` (nil: all), with `look`,
    /// timed or not. The owner needs a PIN first.
    func addSubAccount(name: String, pin: String, maxAge: Int?, look: SubAccountLook, timed: Bool)
        async throws -> SubAccount

    func setMaxAge(id: String, maxAge: Int?) async throws

    func setLook(id: String, look: SubAccountLook) async throws

    /// Turns `id`'s time limit on or off.
    func setTimed(id: String, timed: Bool) async throws

    func remove(id: String) async throws
}

extension SubAccountRepository {
    /// A new sub account with the simple look and no time limit.
    public func addSubAccount(name: String, pin: String, maxAge: Int?) async throws -> SubAccount {
        try await addSubAccount(name: name, pin: pin, maxAge: maxAge, look: .simple, timed: false)
    }
}
