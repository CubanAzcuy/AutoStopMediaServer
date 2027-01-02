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

/// The screen's PIN prompt and account rows.
extension AccountsPresenter {
    /// The PIN sheet for `asking`; nil when it isn't a PIN that's asked for.
    func pinPrompt(for asking: AccountsAsking?) -> PinPrompt? {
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
    func message(wrong: Bool, lockedFor: Duration?) -> String? {
        if let lockedFor { return AccountsText.lockedMessage(lockedFor) }
        return wrong ? wrongPinMessage : nil
    }

    /// One row per user, then their sub accounts; `current` (the account in use) is marked.
    func rows(of saved: [ServerAccounts], current: AccountSession?) -> [AccountRow] {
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
