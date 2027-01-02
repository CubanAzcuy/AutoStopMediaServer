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
private let timeOptions = [15, 30, 45, 60, 90, 105, 120, 180]
    .map { TimeOption(label: AccountsText.timeLabel($0), minutes: $0) }

/// What the presenter keeps between compositions.
private struct AccountsStates {
    /// The saved servers in their saved order, each with its users (tokens stay in here) and their
    /// sub accounts.
    let saved: MutableState<AccountsSavedAccounts>
    let asking: MutableState<AccountsAsking?>
    let request: MutableState<AccountsRequest?>
    let failure: MutableState<String?>
    let current: MutableState<AccountSession?>
    let notice: MutableState<String?>
}

/// Every saved account in one list (server, then user, then that user's sub accounts), the one in
/// use marked. Picking one signs it in with the saved token and opens Home; a user with a PIN, and
/// every sub account, asks for its PIN first. A server with no one saved, or Add server, opens the
/// add flow. While the TV has child profiles, a user with no PIN and the add flow ask for a
/// parent's PIN first. It's shown signed in (to switch account) and signed out (at start).
@Instantiable
public struct AccountsPresenter: Presenter, Instantiable {
    @Received private let accountRepository: any AccountRepository
    @Received private let signInManager: any SignInManager
    private let phrases: any LoadingPhrases

    public init(
        accountRepository: any AccountRepository,
        signInManager: any SignInManager,
        phrases: any LoadingPhrases = DefaultLoadingPhrases(),
    ) {
        self.accountRepository = accountRepository
        self.signInManager = signInManager
        self.phrases = phrases
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<AccountsState, AccountsEvent> {
        let states = self.rememberStates()

        self.FollowsAccounts(states)
        self.AnswersRequests(states, navigator: navigator)

        let eventSink = rememberEventSink { (event: AccountsEvent) in
            self.handle(event, navigator: navigator, states: states)
        }

        let saved = states.saved.value
        return Screen(
            self.stateOf(
                saved: saved,
                asking: states.asking.value,
                current: states.current.value,
                notice: states.failure.value
                    ?? (saved == .failed ? readFailed : states.notice.value),
            ),
            eventSink,
        )
    }

    @Composable
    private func rememberStates() -> AccountsStates {
        let saved = rememberRetained { mutableStateOf(AccountsSavedAccounts.loading) }
        let asking = rememberRetained { mutableStateOf(AccountsAsking?.none) }
        let request = rememberRetained { mutableStateOf(AccountsRequest?.none) }
        let failure = rememberRetained { mutableStateOf(String?.none) }
        let current = remember { mutableStateOf(signInManager.signedIn?.active) }
        let notice = remember { mutableStateOf(signInManager.signOutNotice) }
        return AccountsStates(
            saved: saved,
            asking: asking,
            request: request,
            failure: failure,
            current: current,
            notice: notice,
        )
    }

    /// The saved accounts, the one in use, and why the last sign-out happened.
    @Composable
    private func FollowsAccounts(_ states: AccountsStates) {
        // Read each time it's shown: coming back from adding a server lists it.
        StartedEffect(0) {
            do {
                let accounts = try await self.accountRepository.accounts()
                guard !Task.isCancelled else { return }
                states.saved.value = .loaded(accounts)
            } catch {
                states.saved.value = .failed
            }
        }
        StartedEffect(1) {
            for await graph in self.signInManager.observeSignedIn() {
                states.current.value = graph?.active
            }
        }
        StartedEffect(2) {
            for await why in self.signInManager.observeSignOutNotice() {
                states.notice.value = why
            }
        }
    }

    /// Does what is asked of the repository, and takes what comes of it.
    @Composable
    private func AnswersRequests(_ states: AccountsStates, navigator: any Navigator) {
        WhileSetEffect(states.request.value) { wanted in
            let outcome = await self.run(wanted.job)
            guard !Task.isCancelled else { return }
            switch outcome {
                case .ask(let next):
                    states.asking.value = next
                case .signedIn:
                    states.asking.value = nil
                    navigator.goTo(Main())
                case .openAddServer(let baseUrl):
                    states.asking.value = nil
                    navigator.push(ServerAdd(baseUrl: baseUrl))
                case .failed:
                    states.asking.value = nil
                    states.failure.value = signInFailed
            }
            states.request.value = nil
        }
    }

    private func handle(
        _ event: AccountsEvent,
        navigator: any Navigator,
        states: AccountsStates,
    ) {
        if case .backPressed = event {
            navigator.back()
            return
        }
        let model = AccountsModel(
            asking: states.asking.value,
            request: states.request.value,
            failure: states.failure.value,
        )
        let next = model.after(event, servers: states.saved.value.servers)
        states.failure.value = next.failure
        states.asking.value = next.asking
        states.request.value = next.request
    }

    private func stateOf(
        saved: AccountsSavedAccounts,
        asking: AccountsAsking?,
        current: AccountSession?,
        notice: String?,
    ) -> AccountsState {
        let time: TimePicker? =
            if case .time(let account, _) = asking {
                TimePicker(title: "How long can \(account.name) watch?", options: timeOptions)
            } else {
                nil
            }
        return AccountsState(
            loadingMessage: saved == .loading
                ? self.phrases.message(.selectServer, accent: .jellyfin) : nil,
            rows: self.rows(of: saved.servers, current: current),
            pinPrompt: self.pinPrompt(for: asking),
            timePicker: time,
            notice: notice,
        )
    }

    private func run(_ job: AccountsRequest.Job) async -> AccountsOutcome {
        do {
            switch job {
                case .signIn(let account, let pin, let allowance, let forParent):
                    let result = try await accountRepository.signIn(
                        server: account.server,
                        user: account.user,
                        subAccount: account.subAccount,
                        pin: pin,
                        allowance: allowance,
                    )
                    return outcome(of: result, account: account, pin: pin, forParent: forParent)
                case .addServer(let baseUrl, let pin):
                    return try await addServer(baseUrl, pin: pin)
            }
        } catch {
            return .failed
        }
    }

    private func outcome(
        of result: SignInResult,
        account: AccountsPicked,
        pin: String?,
        forParent: Bool,
    ) -> AccountsOutcome {
        switch result {
            case .signedIn: .signedIn
            case .pinNeeded: .ask(.pin(account, wrong: false))
            case .parentPinNeeded: .ask(.pin(account, wrong: false, forParent: true))
            case .wrongPin: .ask(.pin(account, wrong: true, forParent: forParent))
            case .lockedOut(let wait):
                .ask(.pin(account, wrong: true, lockedFor: wait, forParent: forParent))
            case .timeNeeded: .ask(.time(account, pin: pin))
        }
    }

    /// A parent's PIN first when the TV has child profiles.
    private func addServer(_ baseUrl: String?, pin: String?) async throws -> AccountsOutcome {
        switch try await accountRepository.checkParentPin(pin) {
            case .passed: .openAddServer(baseUrl: baseUrl)
            case .needed: .ask(.addServer(baseUrl: baseUrl, wrong: false))
            case .wrong: .ask(.addServer(baseUrl: baseUrl, wrong: true))
            case .lockedOut(let wait):
                .ask(.addServer(baseUrl: baseUrl, wrong: true, lockedFor: wait))
        }
    }

    /// The PIN sheet for `asking`; nil when it isn't a PIN that's asked for.
    private func pinPrompt(for asking: AccountsAsking?) -> PinPrompt? {
        switch asking {
            case .pin(let account, let wrong, let lockedFor, let forParent):
                forParent
                    // swiftlint:disable:next void_function_in_ternary - the branches are values
                    ? PinPrompt(
                        title: parentPinTitle,
                        message: message(wrong: wrong, lockedFor: lockedFor) ?? parentPinToSignIn,
                    )
                    : PinPrompt(
                        title: "Enter \(account.name)'s PIN",
                        message: message(wrong: wrong, lockedFor: lockedFor),
                    )
            case .addServer(_, let wrong, let lockedFor):
                PinPrompt(
                    title: parentPinTitle,
                    message: message(wrong: wrong, lockedFor: lockedFor) ?? parentPinToAdd,
                )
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
            if server.users.isEmpty {
                return [
                    row(server.server, user: nil, subAccount: nil, signedIn: false, locked: false)
                ]
            }
            return server.users.flatMap { account -> [AccountRow] in
                let user = account.user
                let inUse =
                    current?.baseUrl == server.server.baseUrl && current?.user?.id == user.userId
                let isOwner: Bool = if case .owner = current { true } else { false }
                let currentSub: String? =
                    if case .subAccount(let sub) = current { sub.subAccount.id } else { nil }
                return [
                    row(
                        server.server,
                        user: user,
                        subAccount: nil,
                        signedIn: inUse && isOwner,
                        locked: account.hasPin,
                    )
                ]
                    + account.subAccounts.map { sub in
                        row(
                            server.server,
                            user: user,
                            subAccount: sub,
                            signedIn: inUse && currentSub == sub.id,
                            locked: true,
                        )
                    }
            }
        }
    }

    private func row(
        _ server: SavedServer,
        user: SavedUser?,
        subAccount: SubAccount?,
        signedIn: Bool,
        locked: Bool,
    ) -> AccountRow {
        AccountRow(
            baseUrl: server.baseUrl,
            kind: server.kind,
            serverName: server.name,
            user: user.map {
                AccountUser(userId: $0.userId, name: $0.userName, imageUrl: $0.imageUrl)
            },
            subAccount: subAccount.map {
                SubAccountRow(
                    id: $0.id,
                    name: $0.name,
                    ageLabel: AccountsText.summary($0),
                    timed: $0.timed,
                )
            },
            signedIn: signedIn,
            locked: locked,
        )
    }
}
