import CoreNavigation
import CorePresenter
import CoreStorageApi
import CoreUILogic
import DataAccountApi
import FeatureAccountsApi
import FeatureMainApi
import FeatureServerAddApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// The account being signed in to.
struct AccountsPicked: Hashable {
    var server: SavedServer
    var user: SavedUser
    var subAccount: SubAccount?

    var name: String { subAccount?.name ?? user.userName }
}

/// What still has to be asked before signing in, or before adding a server.
enum AccountsAsking: Hashable {
    /// `wrong`: the last try was; `lockedFor`: and there were too many, so none is taken for that
    /// long. `forParent`: the account has no PIN, so it's a parent's that's asked for.
    case pin(AccountsPicked, wrong: Bool, lockedFor: Duration? = nil, forParent: Bool = false)
    /// The `pin` was right; how long may it watch?
    case time(AccountsPicked, pin: String?)
    /// A parent's PIN, before the add flow opens (for the saved server at `baseUrl`; nil: a new
    /// one).
    case addServer(baseUrl: String?, wrong: Bool, lockedFor: Duration? = nil)
}

/// What is being asked of the repository. One at a time; `number` tells a second try with the same
/// PIN from the first.
struct AccountsRequest: Hashable {
    enum Job: Hashable {
        case signIn(AccountsPicked, pin: String?, allowance: Duration?, forParent: Bool)
        case addServer(baseUrl: String?, pin: String?)
    }

    var number: Int
    var job: Job
}

/// How a request came out.
enum AccountsOutcome {
    case ask(AccountsAsking)
    case signedIn
    case openAddServer(baseUrl: String?)
    case failed
}

/// The saved accounts as far as they've been read.
enum AccountsSavedAccounts: Hashable {
    case loading
    case failed
    case loaded([ServerAccounts])

    var servers: [ServerAccounts] { if case .loaded(let servers) = self { servers } else { [] } }
}

/// What taps and PINs change: what is asked of the user and of the repository, and why the last try
/// failed.
struct AccountsModel: Equatable {
    var asking: AccountsAsking?
    var request: AccountsRequest?
    var failure: String?
}

extension AccountsModel {
    /// The model after `event`, with `servers` as saved. Back leaves the screen and changes nothing
    /// here.
    func after(_ event: AccountsEvent, servers: [ServerAccounts]) -> AccountsModel {
        var next = self
        switch event {
            case .accountClicked(let baseUrl, let userId, let subAccountId):
                guard request == nil,
                    let server = servers.first(where: { $0.server.baseUrl == baseUrl })
                else { break }
                next.failure = nil
                next.request = AccountsRequest.asking(
                    signInJob(on: server, userId: userId, subAccountId: subAccountId)
                )
            case .pinEntered(let pin):
                guard request == nil, let job = job(entering: pin) else { break }
                next.request = AccountsRequest.asking(job)
            case .timePicked(let minutes):
                guard request == nil, case .time(let account, let pin) = asking else { break }
                next.request = AccountsRequest.asking(
                    .signIn(account, pin: pin, allowance: .seconds(minutes * 60), forParent: false)
                )
            case .pinCancelled:
                next.asking = nil
                next.request = nil
            case .addServerClicked:
                guard request == nil else { break }
                next.failure = nil
                next.request = AccountsRequest.asking(.addServer(baseUrl: nil, pin: nil))
            case .backPressed:
                break
        }
        return next
    }

    /// Signing in the account picked on `server`; with no one saved on it, adding someone.
    private func signInJob(on server: ServerAccounts, userId: String?, subAccountId: String?)
        -> AccountsRequest.Job
    {
        guard let account = server.users.first(where: { $0.user.userId == userId }) else {
            return .addServer(baseUrl: server.server.baseUrl, pin: nil)
        }
        let picked = AccountsPicked(
            server: server.server,
            user: account.user,
            subAccount: account.subAccounts.first { $0.id == subAccountId },
        )
        return .signIn(picked, pin: nil, allowance: nil, forParent: false)
    }

    /// What `pin` is for; nil when no PIN was asked for.
    private func job(entering pin: String) -> AccountsRequest.Job? {
        switch asking {
            case .pin(let account, _, _, let forParent):
                .signIn(account, pin: pin, allowance: nil, forParent: forParent)
            case .addServer(let baseUrl, _, _): .addServer(baseUrl: baseUrl, pin: pin)
            case .time, nil: nil
        }
    }
}

extension AccountsRequest {
    /// A new request for `job`.
    static func asking(_ job: Job) -> AccountsRequest {
        AccountsRequest(number: Int.random(in: .min ... .max), job: job)
    }
}
