/// The bottom line while the list of `tab` shows.
func mainKeyLine(_ tab: BrowseTab) -> String {
    let enter = switch tab {
    case .movies: "enter play"
    case .shows: "enter episodes · ^P play"
    case .search: "enter search, then open"
    }
    // ^T (play the other way) is on the title's page, with what it would do now: the line has no room for it.
    return "↑↓ title · tab \(tab.next.label) · \(enter) · ^F favourite · ^W watched · ^D ^U page · ^L who · ^O sign out"
}
