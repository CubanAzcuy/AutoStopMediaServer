import CoreStorageApi
import DataAccountApi
import SafeDI
import SdkApi
import SdkSession

/// `AccountRepository` on the saved servers and the PIN rows; PINs checked with `PinHasher`,
/// guesses slowed by `PinAttempts`.
@Instantiable(fulfillingAdditionalTypes: [AccountRepository.self])
public final class DefaultAccountRepository: AccountRepository, Instantiable {
    /// Whose wrong tries a parent's PIN counts against when nobody is being signed in.
    private static let parentPinTries = AccountKey(baseUrl: "", accountId: "parent-pin")

    @Received let serverStore: any ServerStore
    @Received let accountLockStore: any AccountLockStore
    @Received let signInManager: any SignInManager
    @Received let pinAttempts: PinAttempts
    @Received let accountClock: any AccountClock

    public init(
        serverStore: any ServerStore,
        accountLockStore: any AccountLockStore,
        signInManager: any SignInManager,
        pinAttempts: PinAttempts,
        accountClock: any AccountClock,
    ) {
        self.serverStore = serverStore
        self.accountLockStore = accountLockStore
        self.signInManager = signInManager
        self.pinAttempts = pinAttempts
        self.accountClock = accountClock
    }

    public func accounts() async throws -> [ServerAccounts] {
        var accounts: [ServerAccounts] = []
        for server in try await serverStore.servers() {
            var users: [UserAccount] = []
            for user in try await serverStore.users(baseUrl: server.baseUrl) {
                let hasPin =
                    try await accountLockStore.pin(baseUrl: server.baseUrl, userId: user.userId)
                    != nil
                let subAccounts = try await accountLockStore.subAccounts(
                    baseUrl: server.baseUrl,
                    parentUserId: user.userId,
                )
                users.append(
                    UserAccount(
                        user: user,
                        hasPin: hasPin,
                        subAccounts: subAccounts.map { $0.toSubAccount() },
                    )
                )
            }
            accounts.append(ServerAccounts(server: server, users: users))
        }
        return accounts
    }

    public func signIn(
        server: SavedServer,
        user: SavedUser,
        subAccount: SubAccount?,
        pin: String?,
        allowance: Duration?,
    ) async throws -> SignInResult {
        if let refused = try await refusal(
            pin: pin,
            server: server,
            user: user,
            subAccount: subAccount,
        ) {
            return refused
        }
        if subAccount?.timed == true && allowance == nil { return .timeNeeded }
        try await serverStore.touchUser(baseUrl: server.baseUrl, userId: user.userId)
        let owner = PrimaryAccountOwner(server: server, user: user)
        if let subAccount {
            try await signIn(owner, as: subAccount, allowance: allowance)
        } else {
            await signInManager.signIn(.owner(owner))
        }
        return .signedIn
    }

    /// Why the PIN doesn't let this sign-in through: the account's own, or a parent's where it has
    /// none. Nil when it does.
    private func refusal(
        pin: String?,
        server: SavedServer,
        user: SavedUser,
        subAccount: SubAccount?,
    ) async throws -> SignInResult? {
        let saved =
            if let subAccount {
                try await accountLockStore.subAccount(id: subAccount.id)?.pin
            } else {
                try await accountLockStore.pin(baseUrl: server.baseUrl, userId: user.userId)
            }
        guard saved != nil || subAccount != nil else {
            return try await parentRefusal(pin: pin, user: user)
        }
        guard let pin else { return .pinNeeded }
        guard let saved else { return .wrongPin }
        let accountId = subAccount.map { SubAccountSession.accountIdOf($0.id) } ?? user.userId
        let attempt = pinAttempts.attempt(
            AccountKey(baseUrl: server.baseUrl, accountId: accountId)
        ) {
            PinHasher.matches(pin, salt: saved.salt, expectedHash: saved.hash)
        }
        return switch attempt {
            case .right: nil
            case .wrong: .wrongPin
            case .locked(let wait): .lockedOut(wait: wait)
        }
    }

    private func parentRefusal(pin: String?, user: SavedUser) async throws -> SignInResult? {
        switch try await checkParentPin(pin, signingInAs: user) {
            case .passed: nil
            case .needed: .parentPinNeeded
            case .wrong: .wrongPin
            case .lockedOut(let wait): .lockedOut(wait: wait)
        }
    }

    private func signIn(
        _ owner: PrimaryAccountOwner,
        as subAccount: SubAccount,
        allowance: Duration?,
    ) async throws {
        try await accountLockStore.touchSubAccount(
            id: subAccount.id,
            atMillis: accountClock.nowMillis(),
        )
        let profile = SubProfile(
            id: subAccount.id,
            name: subAccount.name,
            maxAge: subAccount.maxAge,
            look: subAccount.look,
            timed: subAccount.timed,
            allowance: subAccount.timed ? allowance : nil,
        )
        await signInManager.signIn(
            .subAccount(SubAccountSession(owner: owner, subAccount: profile))
        )
    }

    public func checkParentPin(_ pin: String?, signingInAs: SavedUser?) async throws
        -> ParentPinCheck
    {
        let parents = try await parents()
        if parents.isEmpty { return .passed }
        guard let pin else { return .needed }
        var parentPins: [StoredPin] = []
        for parent in parents {
            if let saved = try await accountLockStore.pin(
                baseUrl: parent.baseUrl,
                userId: parent.userId,
            ) {
                parentPins.append(saved)
            }
        }
        let account =
            signingInAs.map { AccountKey(baseUrl: $0.baseUrl, accountId: $0.userId) }
            ?? Self.parentPinTries
        let attempt = pinAttempts.attempt(account) {
            parentPins.contains { saved in
                PinHasher.matches(pin, salt: saved.salt, expectedHash: saved.hash)
            }
        }
        return switch attempt {
            case .right: .passed
            case .wrong: .wrong
            case .locked(let wait): .lockedOut(wait: wait)
        }
    }

    /// The saved users, on any saved server, who have sub accounts. None: this TV has no child
    /// profiles.
    private func parents() async throws -> [SavedUser] {
        var parents: [SavedUser] = []
        for server in try await serverStore.servers() {
            for user in try await serverStore.users(baseUrl: server.baseUrl) {
                // swiftlint:disable:next for_where - where cannot try or await
                if try await
                    !accountLockStore.subAccounts(baseUrl: user.baseUrl, parentUserId: user.userId)
                    .isEmpty
                {
                    parents.append(user)
                }
            }
        }
        return parents
    }
}
