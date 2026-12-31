/// How a program that is not installed is got on this system.
public protocol InstallHints: Sendable {
    /// One short line for the user, e.g. "brew install mpv".
    func hint(for program: String) -> String
}
