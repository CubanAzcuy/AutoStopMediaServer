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

/// What's saved: whether there's a PIN, and the sub accounts.
struct ParentalSaved: Hashable {
    var hasPin: Bool
    var subAccounts: [SubAccount]
}

/// `Saved` as far as it has been read.
enum ParentalSavedState: Hashable {
    case loading
    case failed
    case loaded(ParentalSaved)

    var saved: ParentalSaved? { if case .loaded(let saved) = self { saved } else { nil } }
}

/// Everything the screen keeps; each change is a copy of it.
struct ParentalProgress: DataClass {
    var saved = ParentalSavedState.loading
    /// What's asked for now.
    var step: Step?
    /// After a wrong PIN, or two that didn't match.
    var wrong = false
    /// After too many wrong PINs: how long none is taken.
    var lockedFor: Duration?
    var notice: String?
    /// The sub account whose Trakt is being linked (its code panel shows).
    var traktLinking: String?
    /// A typed PIN or a picked option is being dealt with: no other is taken until it is.
    var isAnswering = false
}

/// What came of a typed PIN or a picked option.
enum ParentalAnswerResult {
    case askNext(Step, wrong: Bool = false, lockedFor: Duration? = nil)
    /// It's saved; `notice` says so ("PIN set").
    case done(notice: String)
    /// The owner's first PIN is saved; the new sub account's `step` follows.
    case pinSetThenAsk(Step)
    case changeTrakt(subAccountId: String)
    /// Thought better of it: nothing changes.
    case cancelled
    case ignored
}
