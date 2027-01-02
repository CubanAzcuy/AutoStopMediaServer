import CoreNavigation
import CorePresenter
import CoreStorageApi
import DataAccountApi
import FeatureMainApi
import IntegrationsTraktApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

private let readFailed = "Couldn't read the saved accounts."
private let changeFailed = "That didn't work. Try again."

/// The signed-in owner's PIN and sub accounts. Each change is a few steps (one sheet at a time);
/// signed in already, so the owner's PIN is only asked for to change it:
/// - Set PIN: type it, type it again. Change PIN: the current one first.
/// - Add sub account (without a PIN of their own, the owner sets one first): a name, its PIN twice,
///   its look, its time limit, then its age limit.
/// - A sub account's line: change its look, its time limit or its age limit, or remove it (asked
///   twice).
/// Sub accounts saved with no owner PIN: the screen starts by asking for one.
/// A forgotten PIN: remove the server and add it again (that clears its PINs and sub accounts).
@Instantiable
public struct ParentalPresenter: Presenter, Instantiable {
    @Received private let signInManager: any SignInManager
    @Received private let subAccountRepository: any SubAccountRepository
    /// Each sub account's Trakt link (linked from here: a sub account has no settings of its own).
    @Received private let traktAccounts: any TraktAccounts

    public init(
        signInManager: any SignInManager,
        subAccountRepository: any SubAccountRepository,
        traktAccounts: any TraktAccounts,
    ) {
        self.signInManager = signInManager
        self.subAccountRepository = subAccountRepository
        self.traktAccounts = traktAccounts
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<ParentalState, ParentalEvent> {
        let graph = rememberSignedIn(signInManager)
        let active = graph?.active
        let session = graph.map { ObjectIdentifier($0) }
        let progress = rememberRetained(key: session) { mutableStateOf(ParentalProgress()) }
        // Each sub account's Trakt link, by its id.
        let traktLinks = rememberRetained(key: session) { mutableStateOf([String: TraktLink]()) }
        let saved = progress.value.saved.saved
        let subAccounts = saved?.subAccounts ?? []
        let subAccountIds = subAccounts.map(\.id)
        let baseUrl = active?.baseUrl ?? ""

        self.ReadsSaved(session: session, progress: progress)
        self.FollowsTraktLinks(
            session: session,
            subAccountIds: subAccountIds,
            baseUrl: baseUrl,
            progress: progress,
            traktLinks: traktLinks,
        )

        let eventSink = rememberEventSink { (event: ParentalEvent) in
            self.handle(
                event,
                navigator: navigator,
                baseUrl: baseUrl,
                progress: progress,
                traktLinks: traktLinks,
            )
        }

        let now = progress.value
        let newName: String? = if case .subName(let name) = now.step { name } else { nil }
        return Screen(
            ParentalState(
                loading: now.saved == .loading,
                userName: active?.displayName ?? "",
                lines: saved.map { $0.lines(userName: active?.displayName ?? "") } ?? [],
                pinPrompt: ParentalText.pinPromptFor(
                    now.step,
                    wrong: now.wrong,
                    lockedFor: now.lockedFor,
                ),
                newName: newName,
                picker: ParentalText.pickerFor(
                    now.step,
                    subAccounts: subAccounts,
                    traktLinks: traktLinks.value,
                ),
                notice: now.notice,
                traktPanel: now.traktLinking.flatMap {
                    TraktText.panel(traktLinks.value[$0] ?? .starting)
                },
            ),
            eventSink,
        )
    }

    @Composable
    private func ReadsSaved(session: ObjectIdentifier?, progress: MutableState<ParentalProgress>) {
        StartedEffect(session) {
            do {
                let read = try await self.readSaved()
                guard !Task.isCancelled else { return }
                let pinMissing = !read.hasPin && !read.subAccounts.isEmpty
                progress.value = progress.value.copy {
                    $0.saved = .loaded(read)
                    if pinMissing && $0.step == nil { $0.step = .newPin(reason: .hasSubAccounts) }
                }
            } catch {
                guard !Task.isCancelled else { return }
                progress.value = progress.value.copy {
                    $0.saved = .failed
                    $0.notice = readFailed
                }
            }
        }
    }

    @Composable
    private func FollowsTraktLinks(
        session: ObjectIdentifier?,
        subAccountIds: [String],
        baseUrl: String,
        progress: MutableState<ParentalProgress>,
        traktLinks: MutableState<[String: TraktLink]>,
    ) {
        StartedEffect([AnyHashable(session), AnyHashable(subAccountIds)]) {
            await withTaskGroup(of: Void.self) { group in
                for subAccountId in subAccountIds {
                    let links = self.traktAccounts.link(
                        account: self.traktKey(of: subAccountId, baseUrl: baseUrl)
                    )
                    group.addTask { @MainActor in
                        for await link in links {
                            guard !Task.isCancelled else { return }
                            traktLinks.value[subAccountId] = link
                            // Linked: the code panel's done.
                            if progress.value.traktLinking == subAccountId, case .linked = link {
                                progress.value = progress.value.copy { $0.traktLinking = nil }
                            }
                        }
                    }
                }
            }
        }
    }

    private func handle(
        _ event: ParentalEvent,
        navigator: any Navigator,
        baseUrl: String,
        progress: MutableState<ParentalProgress>,
        traktLinks: MutableState<[String: TraktLink]>,
    ) {
        switch event {
            case .pinEntered, .optionPicked:
                guard !progress.value.isAnswering, let asked = progress.value.step else { return }
                progress.value = progress.value.copy { $0.isAnswering = true }
                // Not an effect: a save that has started is finished, also when the screen is left.
                Task { @MainActor in
                    await self.answer(
                        event,
                        asked: asked,
                        baseUrl: baseUrl,
                        progress: progress,
                        traktLinks: traktLinks.value,
                    )
                }
            case .backPressed:
                navigator.back()
            case .traktPanelAnswered(let retry):
                guard let subAccountId = progress.value.traktLinking else { return }
                let account = traktKey(of: subAccountId, baseUrl: baseUrl)
                if retry {
                    traktAccounts.startLinking(account: account)
                } else {
                    traktAccounts.cancelLinking(account: account)
                    progress.value = progress.value.copy { $0.traktLinking = nil }
                }
            case .setPinClicked, .addSubAccountClicked, .subAccountClicked, .nameChanged, .nameDone,
                .cancelled:
                progress.value = progress.value.after(event)
        }
    }

    private func readSaved() async throws -> ParentalSaved {
        ParentalSaved(
            hasPin: try await subAccountRepository.hasPin(),
            subAccounts: try await subAccountRepository.subAccounts(),
        )
    }

    /// A typed PIN or a picked option for the step `asked`, from asking the repository to what the
    /// screen shows next.
    @MainActor
    private func answer(
        _ event: ParentalEvent,
        asked: Step,
        baseUrl: String,
        progress: MutableState<ParentalProgress>,
        traktLinks: [String: TraktLink],
    ) async {
        do {
            let result: ParentalAnswerResult
            switch event {
                case .pinEntered(let pin): result = try await answerPin(asked, pin: pin)
                case .optionPicked(let index):
                    result = try await answerOption(asked, index: index, traktLinks: traktLinks)
                default: result = .ignored
            }
            try await apply(
                result,
                asked: asked,
                baseUrl: baseUrl,
                progress: progress,
                traktLinks: traktLinks,
            )
        } catch {
            progress.value = progress.value.copy {
                $0.step = nil
                $0.wrong = false
                $0.notice = changeFailed
            }
        }
        progress.value = progress.value.copy { $0.isAnswering = false }
    }

    /// Takes what came of answering `asked` into `progress`. A step that was cancelled meanwhile
    /// asks for nothing more.
    @MainActor
    private func apply(
        _ result: ParentalAnswerResult,
        asked: Step,
        baseUrl: String,
        progress: MutableState<ParentalProgress>,
        traktLinks: [String: TraktLink],
    ) async throws {
        switch result {
            case .askNext(let step, let wrong, let lockedFor):
                guard progress.value.step == asked else { return }
                progress.value = progress.value.copy {
                    $0.step = step
                    $0.wrong = wrong
                    $0.lockedFor = lockedFor
                }
            case .done(let notice):
                let read = try await readSaved()
                progress.value = progress.value.copy {
                    $0.saved = .loaded(read)
                    if $0.step == asked { $0.step = nil }
                    $0.wrong = false
                    $0.notice = notice
                }
            case .pinSetThenAsk(let step):
                let read = try await readSaved()
                progress.value = progress.value.copy {
                    $0.saved = .loaded(read)
                    if $0.step == asked { $0.step = step }
                    $0.wrong = false
                    $0.lockedFor = nil
                }
            // Links the sub account (its code panel shows), or unlinks it.
            case .changeTrakt(let subAccountId):
                let account = traktKey(of: subAccountId, baseUrl: baseUrl)
                progress.value = progress.value.copy {
                    $0.step = nil
                    $0.wrong = false
                }
                switch traktLinks[subAccountId] ?? .notLinked {
                    case .notLinked, .failed, .starting, .waiting:
                        traktAccounts.startLinking(account: account)
                        progress.value = progress.value.copy {
                            $0.notice = nil
                            $0.traktLinking = subAccountId
                        }
                    case .linked:
                        try await traktAccounts.unlink(account: account)
                        progress.value = progress.value.copy { $0.notice = "Trakt unlinked" }
                    case .unavailable:
                        progress.value = progress.value.copy {
                            $0.notice = TraktText.rowDetail(.unavailable)
                        }
                }
            case .cancelled:
                progress.value = progress.value.copy {
                    $0.step = nil
                    $0.wrong = false
                }
            case .ignored:
                break
        }
    }

    /// Saves once the last step is answered.
    private func answerPin(_ step: Step, pin: String) async throws -> ParentalAnswerResult {
        switch step {
            case .currentPin:
                if try await subAccountRepository.checkPin(pin) { return .askNext(.newPin()) }
                return .askNext(
                    .currentPin,
                    wrong: true,
                    lockedFor: subAccountRepository.pinLockedFor(),
                )
            case .newPin(let reason):
                return .askNext(.confirmPin(first: pin, reason: reason))
            case .confirmPin(let first, let reason):
                if pin != first { return .askNext(.newPin(reason: reason), wrong: true) }
                try await subAccountRepository.setPin(pin)
                return reason == .addingSubAccount
                    ? .pinSetThenAsk(.subName(name: "")) : .done(notice: "PIN set")
            case .subPin(let name):
                return .askNext(.subConfirmPin(name: name, first: pin))
            case .subConfirmPin(let name, let first):
                return pin != first
                    ? .askNext(.subPin(name: name), wrong: true)
                    : .askNext(.subLook(name: name, pin: pin))
            default:
                return .ignored
        }
    }

    /// Saves once the last step is answered. An index that isn't one of the step's options is
    /// ignored.
    private func answerOption(_ step: Step, index: Int, traktLinks: [String: TraktLink])
        async throws -> ParentalAnswerResult
    {
        let look: SubAccountLook? =
            SubAccountLook.allCases.indices.contains(index) ? SubAccountLook.allCases[index] : nil
        switch step {
            case .subLook(let name, let pin):
                guard let look else { return .ignored }
                return .askNext(.subTimed(name: name, pin: pin, look: look))
            case .subTimed(let name, let pin, let picked):
                return .askNext(.subAge(name: name, pin: pin, look: picked, timed: index == 1))
            case .subAge(let name, let pin, let picked, let timed):
                guard ParentalText.ages.indices.contains(index) else { return .ignored }
                _ = try await subAccountRepository.addSubAccount(
                    name: name,
                    pin: pin,
                    maxAge: ParentalText.ages[index],
                    look: picked,
                    timed: timed,
                )
                return .done(notice: "\(name)'s account added: pick it on the Accounts screen")
            case .change(let subAccountId):
                return .ofChange(
                    subAccountId: subAccountId,
                    index: index,
                    traktLink: traktLinks[subAccountId] ?? .notLinked,
                )
            case .changeLook(let subAccountId):
                guard let look else { return .ignored }
                try await subAccountRepository.setLook(id: subAccountId, look: look)
                return .done(notice: "Look changed")
            case .changeTimed(let subAccountId):
                try await subAccountRepository.setTimed(id: subAccountId, timed: index == 1)
                return .done(
                    notice: index == 1
                        ? "Time limit on: a time is asked at sign-in" : "Time limit off"
                )
            case .changeAge(let subAccountId):
                guard ParentalText.ages.indices.contains(index) else { return .ignored }
                try await subAccountRepository.setMaxAge(
                    id: subAccountId,
                    maxAge: ParentalText.ages[index],
                )
                return .done(notice: "Age limit changed")
            case .confirmRemove(let subAccountId):
                switch index {
                    case 0: return .cancelled
                    case 1:
                        try await subAccountRepository.remove(id: subAccountId)
                        return .done(notice: "Account removed")
                    default: return .ignored
                }
            default:
                return .ignored
        }
    }

    /// A sub account's key, for its Trakt link.
    private func traktKey(of subAccountId: String, baseUrl: String) -> AccountKey {
        AccountKey(baseUrl: baseUrl, accountId: SubAccountSession.accountIdOf(subAccountId))
    }
}
