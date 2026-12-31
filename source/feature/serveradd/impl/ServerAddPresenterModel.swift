import CorePresenter
import SdkApi

extension Step {
    /// The step after an `event` that only moves between steps; itself when it doesn't apply here. The others change more than the step.
    func after(_ event: ServerAddEvent, steps: SignInSteps) -> Step {
        switch event {
        case .serverPicked(let server): return steps.picked(self, server: server)
        case .serverToggled(let server): return steps.toggled(self, server: server)
        case .connectSelectedClicked: return steps.connectTicked(self)
        case .enterAddressClicked: return steps.enterAddress(self)
        case .addressChanged(let address):
            if case .enterAddress(let kind, _, _, let account) = self {
                return .enterAddress(kind, address: address, error: nil, account: account)
            }
        case .connectClicked:
            if case .enterAddress(let kind, let address, _, let account) = self, !isBlank(address) {
                return .connecting(kind, address: normalizeServerAddress(address), account: account)
            }
        case .methodPicked(let method): return steps.switched(self, to: method)
        case .nameChanged(let name):
            if case .password(let kind, let server, _, let password, _) = self {
                return .password(kind, server: server, name: name, password: password, error: nil)
            }
        case .passwordChanged(let password):
            if case .password(let kind, let server, let name, _, _) = self {
                return .password(kind, server: server, name: name, password: password, error: nil)
            }
        case .signInClicked:
            if case .password(let kind, let server, let name, let password, _) = self, !isBlank(name) {
                return .signingIn(kind, server: server, name: trimmedName(name), password: password)
            }
        case .newCodeClicked: return steps.newCode(self)
        case .shownOn, .typeHovered, .typePicked, .settingsClicked, .backPressed: break
        }
        return self
    }
}

private func isBlank(_ text: String) -> Bool { text.allSatisfy(\.isWhitespace) }

private func trimmedName(_ name: String) -> String {
    String(name.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
}
