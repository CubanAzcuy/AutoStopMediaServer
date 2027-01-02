/// The bottom line while the list of `tab` shows. `hasTabs`: false for a profile the app gives one
/// list only.
func mainKeyLine(_ tab: BrowseTab, hasTabs: Bool = true) -> String {
    let enter =
        switch tab {
            case .movies: "enter play"
            case .shows: "enter episodes · ^P play"
            case .search: "enter search, then open"
        }
    // ^T (play the other way) is on the title's page, with what it would do now: the line has no
    // room for it.
    return "↑↓ title · " + (hasTabs ? "tab \(tab.next.label) · " : "")
        + "\(enter) · ^F favourite · ^W watched · ^D ^U page · ^L who · ^O sign out"
}
