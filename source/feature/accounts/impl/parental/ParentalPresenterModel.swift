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

    /// What picking the `index`th choice on a sub account's line comes to.
    static func ofChange(subAccountId: String, index: Int, traktLink: TraktLink)
        -> ParentalAnswerResult
    {
        let offered = ChangeChoice.offered(traktLink: traktLink)
        guard offered.indices.contains(index) else { return .ignored }
        return switch offered[index] {
            case .look: .askNext(.changeLook(subAccountId: subAccountId))
            case .timed: .askNext(.changeTimed(subAccountId: subAccountId))
            case .age: .askNext(.changeAge(subAccountId: subAccountId))
            case .trakt: .changeTrakt(subAccountId: subAccountId)
            case .remove: .askNext(.confirmRemove(subAccountId: subAccountId))
        }
    }
}

extension ParentalProgress {
    /// What's kept after an `event` that only changes what's asked for. The others (an answer,
    /// Back, the Trakt panel) change nothing here.
    func after(_ event: ParentalEvent) -> ParentalProgress {
        var next = self
        let hasPin = saved.saved?.hasPin == true
        switch event {
            case .setPinClicked:
                next.step = hasPin ? .currentPin : .newPin()
                next.wrong = false
            case .addSubAccountClicked:
                next.step = hasPin ? .subName(name: "") : .newPin(reason: .addingSubAccount)
                next.wrong = false
            case .subAccountClicked(let subAccountId):
                next.step = .change(subAccountId: subAccountId)
                next.wrong = false
            case .nameChanged(let name):
                if case .subName = step { next.step = .subName(name: name) }
            case .nameDone:
                guard case .subName(let typed) = step else { break }
                let name = String(
                    typed.drop { $0.isWhitespace }.reversed().drop { $0.isWhitespace }.reversed()
                )
                if !name.isEmpty { next.step = .subPin(name: name) }
            case .cancelled:
                next.step = nil
                next.wrong = false
                next.notice = nil
            case .pinEntered, .optionPicked, .backPressed, .traktPanelAnswered:
                break
        }
        return next
    }
}

extension ParentalSaved {
    /// The PIN, each sub account and Add sub account.
    func lines(userName: String) -> [ParentalLine] {
        let pinLine = ParentalLine(
            label: hasPin ? "Change PIN" : "Set PIN",
            detail: hasPin
                ? "Asked before signing in as \(userName)"
                : "4 digits, asked before signing in as \(userName). Needed for sub accounts",
            onOk: .setPinClicked,
        )
        let accountLines = subAccounts.map { account in
            ParentalLine(
                label: account.name,
                detail: "\(ParentalText.summary(account)) · OK to change",
                onOk: .subAccountClicked(subAccountId: account.id),
            )
        }
        let addLine = ParentalLine(
            label: "Add sub account",
            detail: "Its own PIN, a look, a time limit if you like, and an age limit",
            onOk: .addSubAccountClicked,
        )
        return [pinLine] + accountLines + [addLine]
    }
}
