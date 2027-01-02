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

/// What the presenter keeps between compositions.
private struct ParentalStates {
    let progress: MutableState<ParentalProgress>
    /// Each sub account's Trakt link, by its id.
    let traktLinks: MutableState<[String: TraktLink]>
}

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

    private var answers: ParentalAnswers {
        ParentalAnswers(
            subAccountRepository: subAccountRepository,
            traktAccounts: traktAccounts,
        )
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

        let states = ParentalStates(progress: progress, traktLinks: traktLinks)
        self.ReadsSaved(session: session, states: states)
        self.FollowsTraktLinks(
            session: session,
            subAccountIds: subAccountIds,
            baseUrl: baseUrl,
            states: states,
        )

        let eventSink = rememberEventSink { (event: ParentalEvent) in
            self.handle(event, navigator: navigator, baseUrl: baseUrl, states: states)
        }

        return Screen(
            stateOf(
                progress.value,
                userName: active?.displayName ?? "",
                traktLinks: traktLinks.value,
            ),
            eventSink,
        )
    }

    private func stateOf(
        _ now: ParentalProgress,
        userName: String,
        traktLinks: [String: TraktLink],
    ) -> ParentalState {
        let saved = now.saved.saved
        let newName: String? = if case .subName(let name) = now.step { name } else { nil }
        return ParentalState(
            loading: now.saved == .loading,
            userName: userName,
            lines: saved.map { $0.lines(userName: userName) } ?? [],
            pinPrompt: ParentalText.pinPromptFor(
                now.step,
                wrong: now.wrong,
                lockedFor: now.lockedFor,
            ),
            newName: newName,
            picker: ParentalText.pickerFor(
                now.step,
                subAccounts: saved?.subAccounts ?? [],
                traktLinks: traktLinks,
            ),
            notice: now.notice,
            traktPanel: now.traktLinking.flatMap {
                TraktText.panel(traktLinks[$0] ?? .starting)
            },
        )
    }

    @Composable
    private func ReadsSaved(session: ObjectIdentifier?, states: ParentalStates) {
        let progress = states.progress
        StartedEffect(session) {
            do {
                let read = try await self.answers.readSaved()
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
        states: ParentalStates,
    ) {
        let progress = states.progress
        let traktLinks = states.traktLinks
        StartedEffect([AnyHashable(session), AnyHashable(subAccountIds)]) {
            await withTaskGroup(of: Void.self) { group in
                for subAccountId in subAccountIds {
                    let links = self.traktAccounts.link(
                        account: self.answers.traktKey(of: subAccountId, baseUrl: baseUrl)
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
        states: ParentalStates,
    ) {
        let progress = states.progress
        switch event {
            case .pinEntered, .optionPicked:
                guard !progress.value.isAnswering, let asked = progress.value.step else { return }
                progress.value = progress.value.copy { $0.isAnswering = true }
                // Not an effect: a save that has started is finished, also when the screen is left.
                Task { @MainActor in
                    await self.answers.answer(
                        event,
                        asked: asked,
                        baseUrl: baseUrl,
                        progress: progress,
                        traktLinks: states.traktLinks.value,
                    )
                }
            case .backPressed:
                navigator.back()
            case .traktPanelAnswered(let retry):
                guard let subAccountId = progress.value.traktLinking else { return }
                let account = answers.traktKey(of: subAccountId, baseUrl: baseUrl)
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
}
