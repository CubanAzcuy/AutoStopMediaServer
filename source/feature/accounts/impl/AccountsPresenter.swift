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

private let parentPinTitle = "A parent's PIN"
private let parentPinToSignIn = "This profile has no PIN, and this TV has child profiles."
private let parentPinToAdd = "Adding a server needs a parent's PIN on this TV."
private let wrongPinMessage = "That PIN isn't right. Try again."
private let readFailed = "Couldn't read the saved accounts."
private let signInFailed = "That didn't work. Try again."

/// The times a timed sub account can be given at sign-in.
private let timeOptions = [15, 30, 45, 60, 90, 105, 120, 180].map { TimeOption(label: AccountsText.timeLabel($0), minutes: $0) }

/// The account being signed in to.
private struct Picked: Hashable {
    var server: SavedServer
    var user: SavedUser
    var subAccount: SubAccount?

    var name: String { subAccount?.name ?? user.userName }
}

/// What still has to be asked before signing in, or before adding a server.
private enum Asking: Hashable {
    /// `wrong`: the last try was; `lockedFor`: and there were too many, so none is taken for that long. `forParent`: the account has no PIN,
    /// so it's a parent's that's asked for.
    case pin(Picked, wrong: Bool, lockedFor: Duration? = nil, forParent: Bool = false)
    /// The `pin` was right; how long may it watch?
    case time(Picked, pin: String?)
    /// A parent's PIN, before the add flow opens (for the saved server at `baseUrl`; nil: a new one).
    case addServer(baseUrl: String?, wrong: Bool, lockedFor: Duration? = nil)
}

/// What is being asked of the repository. One at a time; `number` tells a second try with the same PIN from the first.
private struct Request: Hashable {
    enum Job: Hashable {
        case signIn(Picked, pin: String?, allowance: Duration?, forParent: Bool)
        case addServer(baseUrl: String?, pin: String?)
    }

    var number: Int
    var job: Job
}

/// How a request came out.
private enum Outcome {
    case ask(Asking)
    case signedIn
    case openAddServer(baseUrl: String?)
    case failed
}

/// The saved accounts as far as they've been read.
private enum SavedAccounts: Hashable {
    case loading
    case failed
    case loaded([ServerAccounts])

    var servers: [ServerAccounts] { if case .loaded(let servers) = self { servers } else { [] } }
}

/// Every saved account in one list (server, then user, then that user's sub accounts), the one in use marked. Picking one signs it in with
/// the saved token and opens Home; a user with a PIN, and every sub account, asks for its PIN first. A server with no one saved, or Add
/// server, opens the add flow. While the TV has child profiles, a user with no PIN and the add flow ask for a parent's PIN first. It's shown
/// signed in (to switch account) and signed out (at start).
@Instantiable
public struct AccountsPresenter: Presenter, Instantiable {
    @Received private let accountRepository: any AccountRepository
    @Received private let signInManager: any SignInManager
    private let phrases: any LoadingPhrases

    public init(accountRepository: any AccountRepository, signInManager: any SignInManager, phrases: any LoadingPhrases = DefaultLoadingPhrases()) {
        self.accountRepository = accountRepository
        self.signInManager = signInManager
        self.phrases = phrases
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<AccountsState, AccountsEvent> {
        // The saved servers in their saved order, each with its users (tokens stay in here) and their sub accounts.
        let saved = rememberRetained { mutableStateOf(SavedAccounts.loading) }
        let asking = rememberRetained { mutableStateOf(Asking?.none) }
        let request = rememberRetained { mutableStateOf(Request?.none) }
        let failure = rememberRetained { mutableStateOf(String?.none) }
        let current = remember { mutableStateOf(signInManager.signedIn?.active) }
        let notice = remember { mutableStateOf(signInManager.signOutNotice) }

        // Read each time it's shown: coming back from adding a server lists it.
        StartedEffect(0) {
            do {
                let accounts = try await accountRepository.accounts()
                guard !Task.isCancelled else { return }
                saved.value = .loaded(accounts)
            } catch {
                saved.value = .failed
            }
        }
        StartedEffect(1) {
            for await graph in signInManager.observeSignedIn() {
                current.value = graph?.active
            }
        }
        StartedEffect(2) {
            for await why in signInManager.observeSignOutNotice() {
                notice.value = why
            }
        }

        WhileSetEffect(request.value) { wanted in
            let outcome = await run(wanted.job)
            guard !Task.isCancelled else { return }
            switch outcome {
            case .ask(let next):
                asking.value = next
            case .signedIn:
                asking.value = nil
                navigator.goTo(Main())
            case .openAddServer(let baseUrl):
                asking.value = nil
                navigator.push(ServerAdd(baseUrl: baseUrl))
            case .failed:
                asking.value = nil
                failure.value = signInFailed
            }
            request.value = nil
        }

        let eventSink = rememberEventSink { (event: AccountsEvent) in
            switch event {
            case .accountClicked(let baseUrl, let userId, let subAccountId):
                guard request.value == nil, let server = saved.value.servers.first(where: { $0.server.baseUrl == baseUrl }) else { return }
                failure.value = nil
                // No one saved on it: sign someone in.
                guard let account = server.users.first(where: { $0.user.userId == userId }) else {
                    request.value = next(.addServer(baseUrl: baseUrl, pin: nil))
                    return
                }
                let picked = Picked(server: server.server, user: account.user,
                                    subAccount: account.subAccounts.first { $0.id == subAccountId })
                request.value = next(.signIn(picked, pin: nil, allowance: nil, forParent: false))
            case .pinEntered(let pin):
                guard request.value == nil else { return }
                switch asking.value {
                case .pin(let account, _, _, let forParent):
                    request.value = next(.signIn(account, pin: pin, allowance: nil, forParent: forParent))
                case .addServer(let baseUrl, _, _):
                    request.value = next(.addServer(baseUrl: baseUrl, pin: pin))
                case .time, nil: break
                }
            case .timePicked(let minutes):
                guard request.value == nil, case .time(let account, let pin) = asking.value else { return }
                request.value = next(.signIn(account, pin: pin, allowance: .seconds(minutes * 60), forParent: false))
            case .pinCancelled:
                asking.value = nil
                request.value = nil
            case .addServerClicked:
                guard request.value == nil else { return }
                failure.value = nil
                request.value = next(.addServer(baseUrl: nil, pin: nil))
            case .backPressed:
                navigator.back()
            }
        }

        let isLoading = saved.value == .loading
        let time: TimePicker? = if case .time(let account, _) = asking.value {
            TimePicker(title: "How long can \(account.name) watch?", options: timeOptions)
        } else {
            nil
        }
        return Screen(
            AccountsState(
                loadingMessage: isLoading ? phrases.message(.selectServer, accent: .jellyfin) : nil,
                rows: rows(of: saved.value.servers, current: current.value),
                pinPrompt: pinPrompt(for: asking.value),
                timePicker: time,
                notice: failure.value ?? (saved.value == .failed ? readFailed : notice.value)),
            eventSink)
    }

    private func next(_ job: Request.Job) -> Request { Request(number: Int.random(in: .min ... .max), job: job) }

    private func run(_ job: Request.Job) async -> Outcome {
        do {
            switch job {
            case .signIn(let account, let pin, let allowance, let forParent):
                let result = try await accountRepository.signIn(server: account.server, user: account.user, subAccount: account.subAccount,
                                                                pin: pin, allowance: allowance)
                return switch result {
                case .signedIn: .signedIn
                case .pinNeeded: .ask(.pin(account, wrong: false))
                case .parentPinNeeded: .ask(.pin(account, wrong: false, forParent: true))
                case .wrongPin: .ask(.pin(account, wrong: true, forParent: forParent))
                case .lockedOut(let wait): .ask(.pin(account, wrong: true, lockedFor: wait, forParent: forParent))
                case .timeNeeded: .ask(.time(account, pin: pin))
                }
            case .addServer(let baseUrl, let pin):
                // A parent's PIN first when the TV has child profiles.
                return switch try await accountRepository.checkParentPin(pin) {
                case .passed: .openAddServer(baseUrl: baseUrl)
                case .needed: .ask(.addServer(baseUrl: baseUrl, wrong: false))
                case .wrong: .ask(.addServer(baseUrl: baseUrl, wrong: true))
                case .lockedOut(let wait): .ask(.addServer(baseUrl: baseUrl, wrong: true, lockedFor: wait))
                }
            }
        } catch {
            return .failed
        }
    }

    /// The PIN sheet for `asking`; nil when it isn't a PIN that's asked for.
    private func pinPrompt(for asking: Asking?) -> PinPrompt? {
        switch asking {
        case .pin(let account, let wrong, let lockedFor, let forParent):
            forParent
                ? PinPrompt(title: parentPinTitle, message: message(wrong: wrong, lockedFor: lockedFor) ?? parentPinToSignIn)
                : PinPrompt(title: "Enter \(account.name)'s PIN", message: message(wrong: wrong, lockedFor: lockedFor))
        case .addServer(_, let wrong, let lockedFor):
            PinPrompt(title: parentPinTitle, message: message(wrong: wrong, lockedFor: lockedFor) ?? parentPinToAdd)
        case .time, nil: nil
        }
    }

    /// Why the last try at a PIN failed, if it did.
    private func message(wrong: Bool, lockedFor: Duration?) -> String? {
        if let lockedFor { return AccountsText.lockedMessage(lockedFor) }
        return wrong ? wrongPinMessage : nil
    }

    /// One row per user, then their sub accounts; `current` (the account in use) is marked.
    private func rows(of saved: [ServerAccounts], current: AccountSession?) -> [AccountRow] {
        saved.flatMap { server -> [AccountRow] in
            if server.users.isEmpty { return [row(server.server, user: nil, subAccount: nil, signedIn: false, locked: false)] }
            return server.users.flatMap { account -> [AccountRow] in
                let user = account.user
                let inUse = current?.baseUrl == server.server.baseUrl && current?.user?.id == user.userId
                let isOwner: Bool = if case .owner = current { true } else { false }
                let currentSub: String? = if case .subAccount(let sub) = current { sub.subAccount.id } else { nil }
                return [row(server.server, user: user, subAccount: nil, signedIn: inUse && isOwner, locked: account.hasPin)]
                    + account.subAccounts.map { sub in
                        row(server.server, user: user, subAccount: sub, signedIn: inUse && currentSub == sub.id, locked: true)
                    }
            }
        }
    }

    private func row(_ server: SavedServer, user: SavedUser?, subAccount: SubAccount?, signedIn: Bool, locked: Bool) -> AccountRow {
        AccountRow(
            baseUrl: server.baseUrl,
            kind: server.kind,
            serverName: server.name,
            user: user.map { AccountUser(userId: $0.userId, name: $0.userName, imageUrl: $0.imageUrl) },
            subAccount: subAccount.map { SubAccountRow(id: $0.id, name: $0.name, ageLabel: AccountsText.summary($0), timed: $0.timed) },
            signedIn: signedIn,
            locked: locked)
    }
}
