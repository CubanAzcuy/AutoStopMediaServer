import FeatureMainApi

/// What a timed account was about to do when it was asked whether it is sure.
enum Leaving: Equatable {
    case toAccounts, signOut
}

/// What the presenter keeps between events.
struct MainModel: Equatable {
    /// The tab showing. It mirrors the tabs' stack (via `tabShown`), so it's right however that
    /// changed.
    var selected: MainTab
    /// The last tab that isn't Search: where closing the search field goes back to.
    var lastTab: MainTab
    var menuOpen = false
    /// A timed account asked to leave, and is being asked if it's sure.
    var confirming: Leaving?
    var signingOut = false

    init(startingOn tab: MainTab) {
        selected = tab
        lastTab = tab == .search ? .home : tab
    }
}

/// What the account signed in allows, as an event finds it.
struct MainAccountFacts: Equatable {
    var signedIn: Bool
    /// Home only, no tabs.
    var homeOnly: Bool
    /// Its time is only for this sign-in: leaving ends it, so it is asked first.
    var timed: Bool
}

/// What an event asks for outside the model.
enum MainStep: Equatable {
    /// Another tab takes the place of the one showing.
    case show(MainTab)
    /// Main is left for the Accounts screen.
    case leaveToAccounts
    /// The Accounts screen over Main: Back returns.
    case openAccounts
    case openSettings
    case search(String, submitted: Bool)
    /// A timed account said it is sure: its time ends, and then it goes to the accounts or is
    /// signed out by that.
    case endTime(thenToAccounts: Bool)
}

extension MainModel {
    // One short case for each event: the table is easier to read whole.
    // swiftlint:disable cyclomatic_complexity
    /// The model after `event`, and what is to be done outside it. The tabs' stack changing comes
    /// back as `tabShown`, so picking a tab only asks for it.
    func after(_ event: MainEvent, account: MainAccountFacts) -> (model: MainModel, step: MainStep?)
    {
        var next = self
        var step: MainStep?
        switch event {
            case .tabShown(let tab):
                next.selected = tab
                if tab != .search { next.lastTab = tab }
            case .tabSelected(let tab):
                next.menuOpen = false
                if !account.homeOnly && tab != selected { step = .show(tab) }
            case .searchActiveChanged(let active):
                step = searchStep(opened: active, homeOnly: account.homeOnly)
            case .searchChanged(let text, let submitted):
                step = .search(text, submitted: submitted)
            case .accountClicked:
                next.menuOpen = account.signedIn
            case .menuDismissed:
                next.menuOpen = false
            case .settingsClicked:
                next.menuOpen = false
                if !account.homeOnly { step = .openSettings }
            case .switchAccountClicked:
                next.menuOpen = false
                // With only Home, switching is leaving. Otherwise Back returns from the accounts.
                if !account.homeOnly {
                    step = .openAccounts
                } else {
                    step = next.leave(timed: account.timed)
                }
            case .signOutClicked:
                next.menuOpen = false
                if account.timed { next.confirming = .signOut } else { next.signingOut = true }
            case .left:
                step = next.leave(timed: account.timed)
            case .leaveAnswered(let leave):
                next.confirming = nil
                if leave, let confirming, account.signedIn {
                    step = .endTime(thenToAccounts: confirming == .toAccounts)
                }
        }
        return (next, step)
    }
    // swiftlint:enable cyclomatic_complexity

    /// Opening search shows the Search screen; closing it goes back to the tab before.
    private func searchStep(opened: Bool, homeOnly: Bool) -> MainStep? {
        if homeOnly { return nil }
        if opened { return selected == .search ? nil : .show(.search) }
        return selected == .search ? .show(lastTab) : nil
    }

    /// Leaving for the accounts: a timed account is asked first.
    private mutating func leave(timed: Bool) -> MainStep? {
        if timed {
            confirming = .toAccounts
            return nil
        }
        return .leaveToAccounts
    }
}
