import Foundation

/// The forms one render chooses between while it runs.
public struct FormGroup: Codable, Equatable, Sendable {
    /// The forms, which are also folder names: `tv` is the folder of the TV's own layouts.
    public var forms: [String]
    /// The form a form falls back to before the general screen: `["desktop": "tv"]`.
    public var fallback: [String: String]
    /// A Swift expression for the form now, of an enum with a case for each form.
    public var current: String
    /// What that expression needs imported.
    public var imports: [String]
    /// The module the expression's types are declared in: imported everywhere but there.
    public var module: String?

    public init(
        forms: [String],
        fallback: [String: String] = [:],
        current: String,
        imports: [String] = [],
        module: String? = nil,
    ) {
        self.forms = forms
        self.fallback = fallback
        self.current = current
        self.imports = imports
        self.module = module
    }
}

/// A package's `screen-fallback.json`.
public struct Settings: Codable, Equatable, Sendable {
    /// The folders, from the package's, that hold modules.
    public var roots: [String]
    /// The platform folder names.
    public var platforms: [String]
    public var groups: [FormGroup]

    public init(roots: [String], platforms: [String], groups: [FormGroup]) {
        self.roots = roots
        self.platforms = platforms
        self.groups = groups
    }

    public var forms: [String] { groups.flatMap(\.forms) }

    public func group(of form: String) -> FormGroup? { groups.first { $0.forms.contains(form) } }

    public static func read(_ path: String) throws -> Settings {
        try JSONDecoder().decode(Settings.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
    }
}

/// Something in the sources that the convention does not allow, said so that a person can fix it.
public struct FallbackProblem: Error, CustomStringConvertible, Equatable {
    /// The file it is about, for the build's list of errors.
    public var file: String
    public var message: String

    public init(_ file: String, _ message: String) {
        self.file = file
        self.message = message
    }

    public var description: String { "\(file):1:1: error: \(message)" }
}
