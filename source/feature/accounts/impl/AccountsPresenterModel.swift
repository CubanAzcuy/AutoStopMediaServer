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
    /// `wrong`: the last try was; `lockedFor`: and there were too many, so none is taken for that long. `forParent`: the account has no PIN,
    /// so it's a parent's that's asked for.
    case pin(AccountsPicked, wrong: Bool, lockedFor: Duration? = nil, forParent: Bool = false)
    /// The `pin` was right; how long may it watch?
    case time(AccountsPicked, pin: String?)
    /// A parent's PIN, before the add flow opens (for the saved server at `baseUrl`; nil: a new one).
    case addServer(baseUrl: String?, wrong: Bool, lockedFor: Duration? = nil)
}

/// What is being asked of the repository. One at a time; `number` tells a second try with the same PIN from the first.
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
