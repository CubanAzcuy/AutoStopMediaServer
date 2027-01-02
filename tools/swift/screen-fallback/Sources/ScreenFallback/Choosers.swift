import Foundation

/// What is written for one module, by file name.
public struct Written: Equatable {
    /// The choosers, in one file.
    public var choosers: String
    /// For each screen with form versions, `NameGeneral.generated.swift`: the copy of its general
    /// screen, or a line saying it has none. A file each, so that what is private in one general
    /// screen stays apart from the next.
    public var generals: [String: String]
}

public let choosersFileName = "ScreenFallback.generated.swift"

public func generalFileName(of screen: String) -> String { screen + "General.generated.swift" }

/// Every screen of the module that has form versions gets a chooser with the screen's own name,
/// which calls the version for the form now. A form without a version falls back as the settings
/// say, and at last to the general screen, which is copied as `NameGeneral` (its own file is not
/// compiled: `replacedFiles`). `compiled`: the module's files that the build compiles, as paths
/// from `folder`. `module`: its name.
public func choosers(module: String, folder: String, compiled: [String], settings: Settings) throws
    -> Written
{
    let onDisk = swiftFiles(under: folder)
    let source = Module(
        name: module,
        folder: folder,
        compiled: Set(compiled),
        onDisk: Set(onDisk),
        settings: settings,
    )
    var imports: Set<String> = []
    var written: [String] = []
    var generals: [String: String] = [:]
    for var screen in formedScreens(in: onDisk, settings: settings) {
        screen.versions = screen.versions.filter { source.compiled.contains($0.file) }
        if screen.versions.isEmpty { continue }
        let made = try chooser(for: screen, in: source)
        written.append(made.text)
        imports.formUnion(made.imports)
        generals[generalFileName(of: screen.name)] = made.generalCopy
    }
    let head =
        """
        // Written by screen-fallback: do not edit. Each screen here has versions for forms; its \
        chooser calls the one for the form now.\n
        """
    return Written(
        choosers: head + imports.sorted().map { $0 + "\n" }.joined()
            + written.map { "\n" + $0 }.joined(),
        generals: generals,
    )
}

/// The module the choosers are written for.
private struct Module {
    var name: String
    var folder: String
    var compiled: Set<String>
    var onDisk: Set<String>
    var settings: Settings
}

/// One screen's chooser, what it imports, and the copy of its general screen.
private struct Chooser {
    var text: String
    var imports: Set<String>
    var generalCopy: String
}

/// A screen's versions for forms, all declared alike.
private struct Versions {
    var group: FormGroup
    var byForm: [String: FormVersion] = [:]
    var shape: Declaration?
    var imports: Set<String> = []
}

private func chooser(for screen: FormedScreen, in module: Module) throws -> Chooser {
    var found = try versions(of: screen, in: module)
    let general = try generalFile(
        of: screen,
        compiled: module.compiled,
        onDisk: module.onDisk,
        settings: module.settings,
        folder: module.folder,
    )
    var copy = "// Written by screen-fallback: \(screen.name) has no general screen.\n"
    if let general { copy = try copyOf(general, of: screen, in: module, versions: &found) }
    guard let shape = found.shape else {
        return Chooser(text: "", imports: found.imports, generalCopy: copy)
    }
    if shape.tail.contains("throws") || shape.tail.contains("async") {
        throw FallbackProblem(
            module.folder + "/" + screen.versions[0].file,
            "\(screen.name) throws or is async: a chooser can't be written for it yet",
        )
    }
    let group = found.group
    var imports = found.imports.union(group.imports.map { "import " + $0 })
    if let home = group.module, home != module.name { imports.insert("import " + home) }
    let cases = try cases(
        of: screen,
        in: module,
        versions: found,
        shape: shape,
        hasGeneral: general != nil,
    )
    let text = text(of: screen, shape: shape, group: group, general: general, cases: cases)
    return Chooser(text: text, imports: imports, generalCopy: copy)
}

/// Reads every version, and checks that they are of one render and declared alike.
private func versions(of screen: FormedScreen, in module: Module) throws -> Versions {
    let first = screen.versions[0]
    guard let group = module.settings.group(of: first.form) else {
        throw FallbackProblem(
            module.folder + "/" + first.file,
            "no form `\(first.form)` in the settings",
        )
    }
    var read = Versions(group: group)
    for version in screen.versions {
        let path = module.folder + "/" + version.file
        guard group.forms.contains(version.form) else {
            throw FallbackProblem(
                path,
                "`\(version.form)` and `\(first.form)` are forms of different renders",
            )
        }
        if read.byForm[version.form] != nil { throw stale(path) }
        read.byForm[version.form] = version
        let function = screen.name + capitalized(version.form)
        let text = try String(contentsOfFile: path, encoding: .utf8)
        guard let found = declaration(of: function, in: text) else {
            throw FallbackProblem(
                path,
                """
                this file is the `\(version.form)` version of \(screen.name): it must declare \
                `func \
                \(function)(…)`, not generic
                """,
            )
        }
        try same(found, as: &read.shape, name: screen.name, path: path)
        read.imports.formUnion(importLines(of: text))
    }
    return read
}

/// The general screen's file under the name `NameGeneral`, checked against the versions.
private func copyOf(
    _ general: String,
    of screen: FormedScreen,
    in module: Module,
    versions: inout Versions,
) throws -> String {
    let name = screen.name
    let path = module.folder + "/" + general
    let text = try String(contentsOfFile: path, encoding: .utf8)
    guard let found = declaration(of: name, in: text), let at = text.range(of: "func \(name)(")
    else {
        throw FallbackProblem(
            path,
            "this file is the general \(name): it must declare `func \(name)(…)`",
        )
    }
    try same(found, as: &versions.shape, name: name, path: path)
    let renamed = text.replacingCharacters(in: at, with: "func \(name)General(")
    // The copy's errors and breakpoints are the file's own.
    return """
        // Written by screen-fallback: do not edit. \(general) with its screen named \
        \(name)General, for the chooser to fall back to.\n
        """
            + "#sourceLocation(file: \"\(path)\", line: 1)\n" + renamed.trimmingTrailingSpace()
            + "\n#sourceLocation()\n"
}

/// A `case` for each form: its version, the one it falls back to, or the general screen.
private func cases(
    of screen: FormedScreen,
    in module: Module,
    versions: Versions,
    shape: Declaration,
    hasGeneral: Bool,
) throws -> [String] {
    let name = screen.name
    var cases: [String] = []
    for form in versions.group.forms {
        var target = String?.some(form)
        var seen: Set<String> = []
        while let asked = target, versions.byForm[asked] == nil, seen.insert(asked).inserted {
            target = versions.group.fallback[asked]
        }
        let function: String
        if let target, versions.byForm[target] != nil {
            function = name + capitalized(target)
        } else if hasGeneral {
            function = name + "General"
        } else {
            throw FallbackProblem(
                module.folder + "/" + screen.versions[0].file,
                """
                \(name) has no version for `\(form)` and no general one: add \
                \(joined(joined(screen.folder, form), name + capitalized(form))).swift or \
                \(joined(screen.folder, name)).swift
                """,
            )
        }
        cases.append(
            """
                case .\(form): \
            \(shape.tail.contains("->") ? "return " : "")\(function)(\(shape.arguments))
            """
        )
    }
    return cases
}

private func text(
    of screen: FormedScreen,
    shape: Declaration,
    group: FormGroup,
    general: String?,
    cases: [String],
) -> String {
    let sources = (screen.versions.map(\.file) + [general].compactMap { $0 }).sorted()
        .joined(separator: ", ")
    return """
        /// \(screen.name), as the form now has it. From \(sources).\n\(shape.prefix)func \
        \(screen.name)(\(shape.parameters))\(shape.tail) {\n    switch \(group.current) {\n
        """
            + cases.joined(separator: "\n") + "\n    }\n}\n"
}

private func stale(_ path: String) -> FallbackProblem {
    FallbackProblem(
        path,
        """
        this file and the one it replaces are both compiled: Package.swift does not know of it. \
        Run `screen-fallback refresh`
        """,
    )
}

/// The general screen's file, which the chooser falls back to: the platform's own if it has one.
/// Nil when there is none.
private func generalFile(
    of screen: FormedScreen,
    compiled: Set<String>,
    onDisk: Set<String>,
    settings: Settings,
    folder: String,
) throws -> String? {
    let general = joined(screen.folder, screen.name + ".swift")
    let own = settings.platforms
        .map { ($0, joined(joined(screen.folder, $0), screen.name + ".swift")) }
        .filter { onDisk.contains($0.1) }
    for file in [general] + own.map(\.1) where compiled.contains(file) {
        throw stale(folder + "/" + file)
    }
    if own.isEmpty { return onDisk.contains(general) ? general : nil }
    // The platform being built is the one whose folders have files in the build.
    let built = settings.platforms.filter { platform in
        compiled.contains { $0.split(separator: "/").dropLast().contains(Substring(platform)) }
    }
    guard built.count == 1 else {
        throw FallbackProblem(
            folder + "/" + own[0].1,
            """
            \(screen.name) has form versions and a platform's own general version, and nothing \
            else in this module says which platform is built: keep the platform's difference in a \
            form's folder instead
            """,
        )
    }
    return own.first { $0.0 == built[0] }?.1 ?? (onDisk.contains(general) ? general : nil)
}

private func same(_ found: Declaration, as shape: inout Declaration?, name: String, path: String)
    throws
{
    if let shape, shape.normalized != found.normalized {
        throw FallbackProblem(
            path,
            """
            every version of \(name) must have the same attributes, parameters and result, \
            written the same way. Here: (\(found.normalized[1])); elsewhere: \
            (\(shape.normalized[1]))
            """,
        )
    }
    shape = shape ?? found
}

private func isImport(_ line: Substring) -> Bool {
    line.hasPrefix("import ") || line.hasPrefix("@testable import ")
}

private func importLines(of text: String) -> [String] {
    text.split(separator: "\n").filter(isImport).map(String.init)
}
