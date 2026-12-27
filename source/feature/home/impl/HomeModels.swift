import CorePresenter
import SdkApi

/// The Home placeholder: who is signed in, and their server's libraries. `account` is nil until that is known.
public struct HomeState: UiState {
    public var account: HomeAccount?
    public var libraries = HomeLibraries.loading
    public var signingOut = false

    public init(account: HomeAccount? = nil, libraries: HomeLibraries = .loading, signingOut: Bool = false) {
        self.account = account
        self.libraries = libraries
        self.signingOut = signingOut
    }
}

/// Who is signed in, where.
public struct HomeAccount: Hashable, Sendable {
    public var id: String
    public var name: String
    public var serverName: String
    public var kind: ServerKind
}

/// The server's libraries as far as they've been read.
public enum HomeLibraries: Hashable, Sendable {
    case loading
    case failed(String)
    case loaded([Library])
}

public enum HomeEvent: UiEvent {
    case retryClicked
    case switchAccountClicked
    case signOutClicked
}
