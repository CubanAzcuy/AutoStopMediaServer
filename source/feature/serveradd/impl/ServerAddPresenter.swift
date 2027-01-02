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
        let step = rememberRetained {
            mutableStateOf(self.key.baseUrl.map { Step.openingSaved(baseUrl: $0) } ?? .chooseType)
        }
        let background = rememberRetained { mutableStateOf(ServerKind.jellyfin) }
        // Deep link: the saved server a user is being added to. Back then leaves the screen.
        let addingTo = rememberRetained { mutableStateOf(self.key.baseUrl) }
        // Servers found so far, while they're being looked for.
        let found = rememberRetained { mutableStateOf([DiscoveredServer]()) }
        let device = rememberRetained { mutableStateOf(ServerAddDevice.phone) }
        // Back out of the screen: its work stops now, not once it has animated away.
        let leaving = remember { mutableStateOf(false) }

        // The current step's work. It stops when the step changes, and starts again when the screen
        // is back. (Read before the effect: it starts a moment later, when the step may already be
        // the next one.)
        let now = step.value
        let isLeaving = leaving.value
        StartedEffect([AnyHashable(now), AnyHashable(isLeaving)]) {
            if isLeaving { return }
            if case .signedIn(_, let shown) = now {
                if case .connectedPartly = shown {
                    try? await Task.sleep(for: self.noticeTime)
                } else {
                    try? await Task.sleep(for: beforeLeaving)
                }
                if !Task.isCancelled { navigator.goTo(Main()) }
                return
            }
            let next = await steps.next(now, addingTo: addingTo.value, device: device.value) {
                server in
                found.value = found.value.filter { $0.id != server.id } + [server]
            }
            // A late answer for a step that has been left is dropped.
            guard let next, !Task.isCancelled, step.value == now else { return }
            if case .openingSaved = now, next == .chooseType { addingTo.value = nil }
            if let kind = next.kind { background.value = kind }
            step.value = next
        }

        let eventSink = rememberEventSink { (event: ServerAddEvent) in
            switch event {
                case .shownOn(let kindOfDevice): device.value = kindOfDevice
                case .typeHovered(let kind): background.value = kind
                case .typePicked(let kind):
                    guard step.value == .chooseType else { return }
                    background.value = kind
                    found.value = []
                    step.value = steps.first(kind)
                case .serverPicked(let server):
                    step.value = steps.picked(step.value, server: server)
                case .serverToggled(let server):
                    step.value = steps.toggled(step.value, server: server)
                case .connectSelectedClicked: step.value = steps.connectTicked(step.value)
                case .enterAddressClicked: step.value = steps.enterAddress(step.value)
                case .addressChanged(let address):
                    if case .enterAddress(let kind, _, _, let account) = step.value {
                        step.value = .enterAddress(
                            kind,
                            address: address,
                            error: nil,
                            account: account,
                        )
                    }
                case .connectClicked:
                    if case .enterAddress(let kind, let address, _, let account) = step.value,
                        !isBlank(address)
                    {
                        step.value = .connecting(
                            kind,
                            address: normalizeServerAddress(address),
                            account: account,
                        )
                    }
                case .methodPicked(let method): step.value = steps.switched(step.value, to: method)
                case .nameChanged(let name):
                    if case .password(let kind, let server, _, let password, _) = step.value {
                        step.value = .password(
                            kind,
                            server: server,
                            name: name,
                            password: password,
                            error: nil,
                        )
                    }
                case .passwordChanged(let password):
                    if case .password(let kind, let server, let name, _, _) = step.value {
                        step.value = .password(
                            kind,
                            server: server,
                            name: name,
                            password: password,
                            error: nil,
                        )
                    }
                case .signInClicked:
                    if case .password(let kind, let server, let name, let password, _) = step.value,
                        !isBlank(name)
                    {
                        step.value = .signingIn(
                            kind,
                            server: server,
                            name: trimmedName(name),
                            password: password,
                        )
                    }
                case .newCodeClicked: step.value = steps.newCode(step.value)
                case .settingsClicked: navigator.push(Settings())
                case .backPressed:
                    if addingTo.value == nil, let back = steps.back(step.value) {
                        step.value = back
                    } else {
                        leaving.value = true
                        navigator.back()
                    }
            }
        }

        return Screen(
            ServerAddState(
                background: background.value,
                panel: steps.panel(now, found: found.value),
            ),
            eventSink,
        )
    }
}

private func isBlank(_ text: String) -> Bool { text.allSatisfy(\.isWhitespace) }

private func trimmedName(_ name: String) -> String {
    String(name.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
}
