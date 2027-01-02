import CoreNavigation
import CorePresenter
import CoreStorageApi
import CoreUILogic
import FeatureMainApi
import FeatureServerAddApi
import FeatureSettingsApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// After signing in, the panel stays up for a beat before Home opens.
private let beforeLeaving = Duration.milliseconds(333)

/// What the presenter keeps between compositions.
private struct ServerAddStates {
    let step: MutableState<Step>
    let background: MutableState<ServerKind>
    /// Deep link: the saved server a user is being added to. Back then leaves the screen.
    let addingTo: MutableState<String?>
    /// Servers found so far, while they're being looked for.
    let found: MutableState<[DiscoveredServer]>
    let device: MutableState<ServerAddDevice>
    /// Back out of the screen: its work stops now, not once it has animated away.
    let leaving: MutableState<Bool>
}

/// Adding a server, all on one screen: pick the type, find it on the network (Jellyfin) or type its
/// address, connect, then sign in (a name and password, or a code to approve). Saves the server and
/// the signed-in user, starts their session and opens Home.
///
/// Deep link: `ServerAdd.baseUrl` (a saved server) adds a user to it, starting at its sign-in; Back
/// from anywhere then leaves the screen.
///
/// It's a state machine: a `Step` says where it is and holds only what that step has. `SignInSteps`
/// does the current step's work and says which comes next; changing step (Back) stops that work.
@Instantiable
public struct ServerAddPresenter: Presenter, Instantiable {
    /// The screen's key. It says which saved server a user is added to.
    @Forwarded private let key: ServerAdd
    @Received private let mediaApis: any MediaApis
    @Received private let serverStore: any ServerStore
    @Received private let completeSignIn: CompleteSignIn
    @Received private let serverAddressRules: any ServerAddressRules
    private let phrases: any LoadingPhrases
    private let pollInterval: Duration
    /// How long the panel stays up instead when it says that some servers failed: long enough to
    /// read.
    private let noticeTime: Duration

    public init(
        key: ServerAdd,
        mediaApis: any MediaApis,
        serverStore: any ServerStore,
        completeSignIn: CompleteSignIn,
        serverAddressRules: any ServerAddressRules = EveryServerAddress(),
        phrases: any LoadingPhrases = DefaultLoadingPhrases(),
        pollInterval: Duration = .seconds(3),
        noticeTime: Duration = .seconds(4),
    ) {
        self.key = key
        self.mediaApis = mediaApis
        self.serverStore = serverStore
        self.completeSignIn = completeSignIn
        self.serverAddressRules = serverAddressRules
        self.phrases = phrases
        self.pollInterval = pollInterval
        self.noticeTime = noticeTime
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<ServerAddState, ServerAddEvent> {
        let steps = SignInSteps(
            mediaApis: self.mediaApis,
            serverStore: self.serverStore,
            completeSignIn: self.completeSignIn,
            serverAddressRules: self.serverAddressRules,
            phrases: self.phrases,
            pollInterval: self.pollInterval,
        )
        let states = self.rememberStates()
        // Read before the effect in it: that starts a moment later, when the step may already be
        // the next one.
        let now = states.step.value
        self.RunsStep(now, steps: steps, states: states, navigator: navigator)

        let eventSink = rememberEventSink { (event: ServerAddEvent) in
            self.handle(event, navigator: navigator, steps: steps, states: states)
        }

        return Screen(
            ServerAddState(
                background: states.background.value,
                panel: steps.panel(now, found: states.found.value),
            ),
            eventSink,
        )
    }

    @Composable
    private func rememberStates() -> ServerAddStates {
        let step = rememberRetained {
            mutableStateOf(self.key.baseUrl.map { Step.openingSaved(baseUrl: $0) } ?? .chooseType)
        }
        let background = rememberRetained { mutableStateOf(ServerKind.jellyfin) }
        let addingTo = rememberRetained { mutableStateOf(self.key.baseUrl) }
        let found = rememberRetained { mutableStateOf([DiscoveredServer]()) }
        let device = rememberRetained { mutableStateOf(ServerAddDevice.phone) }
        let leaving = remember { mutableStateOf(false) }
        return ServerAddStates(
            step: step,
            background: background,
            addingTo: addingTo,
            found: found,
            device: device,
            leaving: leaving,
        )
    }

    /// The current step's work. It stops when the step changes, and starts again when the screen is
    /// back.
    @Composable
    private func RunsStep(
        _ now: Step,
        steps: SignInSteps,
        states: ServerAddStates,
        navigator: any Navigator,
    ) {
        let isLeaving = states.leaving.value
        StartedEffect([AnyHashable(now), AnyHashable(isLeaving)]) {
            if isLeaving { return }
            if case .signedIn(_, let shown) = now {
                await self.leave(after: shown, navigator: navigator)
                let value =
                return value
            }
            await self.work(now, steps: steps, states: states)
        }
    }

    /// Home opens once the panel has been read.
    @MainActor
    private func leave(after shown: ServerAddPanel, navigator: any Navigator) async {
        if case .connectedPartly = shown {
            try? await Task.sleep(for: noticeTime)
        } else {
            try? await Task.sleep(for: beforeLeaving)
        }
        if !Task.isCancelled { navigator.goTo(Main()) }
    }

    @MainActor
    private func work(_ now: Step, steps: SignInSteps, states: ServerAddStates) async {
        let next = await steps.next(
            now,
            addingTo: states.addingTo.value,
            device: states.device.value,
        ) { server in
            states.found.value = states.found.value.filter { $0.id != server.id } + [server]
        }
        // A late answer for a step that has been left is dropped.
        guard let next, !Task.isCancelled, states.step.value == now else { return }
        if case .openingSaved = now, next == .chooseType { states.addingTo.value = nil }
        if let kind = next.kind { states.background.value = kind }
        states.step.value = next
    }

    private func handle(
        _ event: ServerAddEvent,
        navigator: any Navigator,
        steps: SignInSteps,
        states: ServerAddStates,
    ) {
        switch event {
            case .shownOn(let kindOfDevice): states.device.value = kindOfDevice
            case .typeHovered(let kind): states.background.value = kind
            case .typePicked(let kind):
                guard states.step.value == .chooseType else { return }
                states.background.value = kind
                states.found.value = []
                states.step.value = steps.first(kind)
            case .settingsClicked: navigator.push(Settings())
            case .backPressed: back(navigator: navigator, steps: steps, states: states)
            default: states.step.value = stepAfter(event, from: states.step.value, steps: steps)
        }
    }

    private func back(navigator: any Navigator, steps: SignInSteps, states: ServerAddStates) {
        if states.addingTo.value == nil, let back = steps.back(states.step.value) {
            states.step.value = back
        } else {
            states.leaving.value = true
            navigator.back()
        }
    }

    /// The step an event on the panel leads to.
    private func stepAfter(_ event: ServerAddEvent, from step: Step, steps: SignInSteps) -> Step {
        switch event {
            case .serverPicked(let server): steps.picked(step, server: server)
            case .serverToggled(let server): steps.toggled(step, server: server)
            case .connectSelectedClicked: steps.connectTicked(step)
            case .enterAddressClicked: steps.enterAddress(step)
            case .methodPicked(let method): steps.switched(step, to: method)
            case .newCodeClicked: steps.newCode(step)
            case .addressChanged, .connectClicked: addressStep(event, from: step)
            default: passwordStep(event, from: step)
        }
    }
}

/// Typing the address, and connecting to it.
private func addressStep(_ event: ServerAddEvent, from step: Step) -> Step {
    guard case .enterAddress(let kind, let address, _, let account) = step else { return step }
    if case .addressChanged(let typed) = event {
        return .enterAddress(kind, address: typed, error: nil, account: account)
    }
    if isBlank(address) { return step }
    return .connecting(kind, address: normalizeServerAddress(address), account: account)
}

/// Typing a name and a password, and signing in with them.
private func passwordStep(_ event: ServerAddEvent, from step: Step) -> Step {
    guard case .password(let kind, let server, let name, let password, _) = step else {
        return step
    }
    switch event {
        case .nameChanged(let typed):
            return .password(kind, server: server, name: typed, password: password, error: nil)
        case .passwordChanged(let typed):
            return .password(kind, server: server, name: name, password: typed, error: nil)
        case .signInClicked where !isBlank(name):
            return .signingIn(kind, server: server, name: trimmedName(name), password: password)
        default:
            return step
    }
}

private func isBlank(_ text: String) -> Bool { text.allSatisfy(\.isWhitespace) }

private func trimmedName(_ name: String) -> String {
    String(name.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
}
