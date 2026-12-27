/// How a sub account's app looks (its time limit is separate). Here, and not in SdkSession as in Kotlin, because the account contracts need it
/// too. The raw value is how it is saved.
public enum SubAccountLook: String, Codable, Hashable, Sendable, CaseIterable {
    /// The whole app (tabs, search, details); its age limit still filters everything.
    case full
    /// Its own Home (rows) only, and the overview page.
    case simple
    /// A grid of posters: OK plays, and a search that lists episodes to play.
    case grid
}
