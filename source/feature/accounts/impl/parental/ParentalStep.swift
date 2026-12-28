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

    /// A sub account's line: Look, Time limit, Age limit, Trakt or Remove account.
    case change(subAccountId: String)
    case changeLook(subAccountId: String)
    case changeTimed(subAccountId: String)
    case changeAge(subAccountId: String)

    /// Remove account was picked: is it meant?
    case confirmRemove(subAccountId: String)
}
