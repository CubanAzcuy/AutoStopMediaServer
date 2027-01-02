import CoreStorageApi
import DataAccountApi
import SdkApi

extension StoredSubAccount {
    /// A saved sub account as the app sees it (its PIN stays in storage).
    func toSubAccount() -> SubAccount {
        SubAccount(id: id, name: name, maxAge: maxAge, look: lookOf(look), timed: timed)
    }
}

/// A saved look; anything unknown is simple (the safer).
func lookOf(_ code: String) -> SubAccountLook { SubAccountLook(rawValue: code) ?? .simple }
