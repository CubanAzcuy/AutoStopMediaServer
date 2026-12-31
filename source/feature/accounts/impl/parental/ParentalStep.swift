import IntegrationsTraktApi
import SdkApi

/// Why the owner is choosing a PIN.
enum PinReason: Hashable {
    /// They picked Set PIN or Change PIN.
    case ownerAsked

    /// They're adding a sub account and have none yet: the account's steps follow.
    case addingSubAccount

    /// They have sub accounts and no PIN.
    case hasSubAccounts
}

/// Where a change is up to.
enum Step: Hashable {
    case currentPin
    case newPin(reason: PinReason = .ownerAsked)
    case confirmPin(first: String, reason: PinReason = .ownerAsked)

    case subName(name: String)
    case subPin(name: String)
    case subConfirmPin(name: String, first: String)
    case subLook(name: String, pin: String)
    case subTimed(name: String, pin: String, look: SubAccountLook)
    case subAge(name: String, pin: String, look: SubAccountLook, timed: Bool)

    /// A sub account's line: one of its `ChangeChoice`s.
    case change(subAccountId: String)
    case changeLook(subAccountId: String)
    case changeTimed(subAccountId: String)
    case changeAge(subAccountId: String)

    /// Remove account was picked: is it meant?
    case confirmRemove(subAccountId: String)
}

/// What can be done to a sub account, in the order offered.
enum ChangeChoice: CaseIterable {
    case look, timed, age, trakt, remove

    /// All of them, without Trakt in a build that has no Trakt key.
    static func offered(traktLink: TraktLink) -> [ChangeChoice] {
        traktLink == .unavailable ? allCases.filter { $0 != .trakt } : allCases
    }
}
