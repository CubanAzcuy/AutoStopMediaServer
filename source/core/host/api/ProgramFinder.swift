/// Finds a program the user has installed, by the name it is started with ("mpv").
public protocol ProgramFinder: Sendable {
    /// The whole path of `program`, or nil when it isn't installed where programs are looked for.
    func path(of program: String) -> String?
}
