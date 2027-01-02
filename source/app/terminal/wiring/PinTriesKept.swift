import CoreStorageApi
import DataAccountApi
import DataAccountImpl

/// The app's accounts, with the wrong PIN tries kept over a restart of the command: read from the terminal's folder when this is
/// made, and written after every try at a PIN, before the screen hears how it went. The counting and the waits are the app's own
/// (`PinAttempts`).
final class PinTriesKept: AccountRepository {
    private let repository: any AccountRepository
    private let attempts: PinAttempts
    private let file: PinTriesFile

    /// `attempts`: the same one `repository` counts with.
    init(_ repository: any AccountRepository, attempts: PinAttempts, file: PinTriesFile) {
        self.repository = repository
        self.attempts = attempts
        self.file = file
        attempts.restore(file.read())
    }

    func accounts() async throws -> [ServerAccounts] { try await repository.accounts() }

    func signIn(
        server: SavedServer,
        user: SavedUser,
        subAccount: SubAccount?,
        pin: String?,
        allowance: Duration?,
    ) async throws -> SignInResult {
        // Also when the sign-in fails after the PIN was tried.
        defer { if pin != nil { file.write(attempts.saved()) } }
        return try await repository.signIn(
            server: server,
            user: user,
            subAccount: subAccount,
            pin: pin,
            allowance: allowance,
        )
    }

    func checkParentPin(_ pin: String?, signingInAs: SavedUser?) async throws -> ParentPinCheck {
        defer { if pin != nil { file.write(attempts.saved()) } }
        return try await repository.checkParentPin(pin, signingInAs: signingInAs)
    }
}
