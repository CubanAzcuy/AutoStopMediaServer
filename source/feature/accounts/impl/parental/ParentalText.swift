import DataAccountApi
import IntegrationsTraktApi
import SdkApi

private let ownerPinFirstTitle = "First, a PIN for your own profile"
private let ownerPinFirstHint = "Without it, anyone could switch from a child's profile to yours."

/// Parental controls' words: each step's question and choices.
enum ParentalText {
    /// The ages a sub account can be limited to (it shows titles suitable up to it); nil: all.
    static let ages: [Int?] = [nil] + (2...17).map { $0 }

    private static let ageOptions = ages.map { age in
        PickOption(age.map { "Up to \($0)" } ?? "All ages")
    }

    private static let lookOptions = SubAccountLook.allCases.map { look in
        PickOption(lookLabel(look), lookDetail(look))
    }

    /// The time limit: off, or on (index 1).
    private static let timedOptions = [
        PickOption("No time limit", "Watch as long as they like"),
        PickOption("Time limit", "A time is picked at each sign-in; only what fits is offered"),
    ]

    /// Removing is asked again: keeping it (index 0, focused first), or removing it (index 1).
    private static let confirmRemoveOptions = [
        PickOption("Keep it"), PickOption("Remove it", "This can't be undone"),
    ]

    static func ageLabel(_ maxAge: Int?) -> String { AccountsText.ageLabel(maxAge) }

    static func lookLabel(_ look: SubAccountLook) -> String { AccountsText.lookLabel(look) }

    /// "Poster grid · Timed · Up to age 8".
    static func summary(_ account: SubAccount) -> String { AccountsText.summary(account) }

    private static func lookDetail(_ look: SubAccountLook) -> String {
        switch look {
            case .full: "The whole app, with its age limit"
            case .simple: "Its own Home with rows, and a page for each title"
            case .grid: "A grid of posters: OK plays it; search lists episodes"
        }
    }

    /// The choice a `step` asks for; nil: it asks for something else.
    static func pickerFor(
        _ step: Step?,
        subAccounts: [SubAccount],
        traktLinks: [String: TraktLink],
    ) -> OptionPicker? {
        switch step {
            case .subLook, .subTimed, .subAge: return newAccountPicker(step)
            case .changeLook, .changeTimed, .changeAge:
                return editPicker(step, subAccounts: subAccounts)
            case .change(let id):
                let traktLink = traktLinks[id] ?? .notLinked
                let options = ChangeChoice.offered(traktLink: traktLink)
                    .map { changeOption($0, traktLink: traktLink) }
                return OptionPicker(
                    title: name(of: id, in: subAccounts),
                    options: options,
                    selected: nil,
                )
            case .confirmRemove(let id):
                return OptionPicker(
                    title: "Remove \(name(of: id, in: subAccounts))'s account?",
                    options: confirmRemoveOptions,
                    selected: nil,
                )
            case .currentPin, .newPin, .confirmPin, .subName, .subPin, .subConfirmPin, nil:
                return nil
        }
    }

    /// The choices for an account being added.
    private static func newAccountPicker(_ step: Step?) -> OptionPicker? {
        switch step {
            case .subLook(let name, _):
                return OptionPicker(title: "\(name)'s look", options: lookOptions, selected: nil)
            case .subTimed(let name, _, _):
                return OptionPicker(
                    title: "A time limit for \(name)?",
                    options: timedOptions,
                    selected: nil,
                )
            case .subAge(let name, _, _, _):
                return OptionPicker(
                    title: "\(name)'s age limit",
                    options: ageOptions,
                    selected: nil,
                )
            default: return nil
        }
    }

    /// The choices for changing a saved account's look, time limit or age limit.
    private static func editPicker(_ step: Step?, subAccounts: [SubAccount]) -> OptionPicker? {
        switch step {
            case .changeLook(let id):
                let account = subAccounts.first { $0.id == id }
                return OptionPicker(
                    title: "\(name(of: id, in: subAccounts))'s look",
                    options: lookOptions,
                    selected: account.flatMap { SubAccountLook.allCases.firstIndex(of: $0.look) },
                )
            case .changeTimed(let id):
                let account = subAccounts.first { $0.id == id }
                return OptionPicker(
                    title: "\(name(of: id, in: subAccounts))'s time limit",
                    options: timedOptions,
                    selected: account.map { $0.timed ? 1 : 0 },
                )
            case .changeAge(let id):
                let account = subAccounts.first { $0.id == id }
                return OptionPicker(
                    title: "\(name(of: id, in: subAccounts))'s age limit",
                    options: ageOptions,
                    selected: account.flatMap { ages.firstIndex(of: $0.maxAge) },
                )
            default: return nil
        }
    }

    private static func changeOption(_ choice: ChangeChoice, traktLink: TraktLink) -> PickOption {
        switch choice {
            case .look: PickOption("Look")
            case .timed: PickOption("Time limit")
            case .age: PickOption("Age limit")
            case .trakt: PickOption(TraktText.rowLabel, TraktText.rowDetail(traktLink))
            case .remove: PickOption("Remove account", removeDetail(traktLink: traktLink))
        }
    }

    /// What goes with a removed account; a build without a Trakt key has no Trakt link to speak of.
    private static func removeDetail(traktLink: TraktLink) -> String {
        traktLink == .unavailable
            ? "And its favourites and watch progress"
            : "And its favourites, watch progress and Trakt link"
    }

    private static func name(of subAccountId: String, in subAccounts: [SubAccount]) -> String {
        subAccounts.first { $0.id == subAccountId }?.name ?? "Sub account"
    }

    /// "Too many tries. Wait 30 seconds." (`wait` rounded up; in minutes from one up).
    static func lockedMessage(_ wait: Duration) -> String { AccountsText.lockedMessage(wait) }

    /// The PIN a `step` asks for (`wrong`: after a wrong try; `lockedFor`: too many); nil: it asks
    /// for something else.
    static func pinPromptFor(_ step: Step?, wrong: Bool, lockedFor: Duration? = nil) -> PinPrompt? {
        let title: String
        var hint: String?
        var mismatch = false
        switch step {
            case .currentPin:
                title = "Enter your current PIN"
            case .newPin(let reason):
                title = reason == .ownerAsked ? "Choose a 4-digit PIN" : ownerPinFirstTitle
                hint = reason == .ownerAsked ? nil : ownerPinFirstHint
                mismatch = true
            case .confirmPin:
                title = "Enter it again"
            case .subPin(let name):
                title = "Choose \(name)'s PIN"
                mismatch = true
            case .subConfirmPin(let name, _):
                title = "Enter \(name)'s PIN again"
            default:
                return nil
        }
        let message: String? =
            if !wrong {
                hint
            } else if let lockedFor {
                lockedMessage(lockedFor)
            } else if mismatch {
                "The two didn't match. Start again."
            } else {
                "That PIN isn't right. Try again."
            }
        return PinPrompt(title: title, message: message)
    }
}
