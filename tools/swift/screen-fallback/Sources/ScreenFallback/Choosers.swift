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
    let compiled = Set(compiled)
    var imports: Set<String> = []
    var written: [String] = []
    var generals: [String: String] = [:]
    for var screen in formedScreens(in: onDisk, settings: settings) {
        screen.versions = screen.versions.filter { compiled.contains($0.file) }
        if screen.versions.isEmpty { continue }
        var general = "// Written by screen-fallback: \(screen.name) has no general screen.\n"
        written.append(
            try chooser(
                for: screen,
                folder: folder,
                compiled: compiled,
                onDisk: Set(onDisk),
                settings: settings,
                module: module,
                imports: &imports,
                general: &general,
            )
        )
        generals[generalFileName(of: screen.name)] = general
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

private func chooser(
    for screen: FormedScreen,
    folder: String,
    compiled: Set<String>,
    onDisk: Set<String>,
    settings: Settings,
    module: String,
    imports: inout Set<String>,
    general copy: inout String,
) throws -> String {
    let name = screen.name
    let first = screen.versions[0]
    guard let group = settings.group(of: first.form) else {
        throw FallbackProblem(folder + "/" + first.file, "no form `\(first.form)` in the settings")
    }
    var byForm: [String: FormVersion] = [:]
    var shape: Declaration?
    var parts: [String] = []
    for version in screen.versions {
        let path = folder + "/" + version.file
        guard group.forms.contains(version.form) else {
            throw FallbackProblem(
                path,
                "`\(version.form)` and `\(first.form)` are forms of different renders",
            )
        }
        if byForm[version.form] != nil { throw stale(path) }
        byForm[version.form] = version
        let function = name + capitalized(version.form)
        let text = try String(contentsOfFile: path, encoding: .utf8)
        guard let found = declaration(of: function, in: text) else {
            throw FallbackProblem(
                path,
                """
                this file is the `\(version.form)` version of \(name): it must declare `func \
                \(function)(…)`, not generic
                """,
            )
        }
        try same(found, as: &shape, name: name, path: path)
        imports.formUnion(importLines(of: text))
    }
    let general = try generalFile(
        of: screen,
        compiled: compiled,
        onDisk: onDisk,
        settings: settings,
        folder: folder,
    )
    if let general {
        let path = folder + "/" + general
        let text = try String(contentsOfFile: path, encoding: .utf8)
        guard let found = declaration(of: name, in: text), let at = text.range(of: "func \(name)(")
        else {
            throw FallbackProblem(
                path,
                "this file is the general \(name): it must declare `func \(name)(…)`",
            )
        }
        try same(found, as: &shape, name: name, path: path)
        let renamed = text.replacingCharacters(in: at, with: "func \(name)General(")
        // The copy's errors and breakpoints are the file's own.
        copy =
            """
            // Written by screen-fallback: do not edit. \(general) with its screen named \
            \(name)General, for the chooser to fall back to.\n
            """
            + "#sourceLocation(file: \"\(path)\", line: 1)\n" + renamed.trimmingTrailingSpace()
            + "\n#sourceLocation()\n"
    }
    guard let shape else { return "" }
    if shape.tail.contains("throws") || shape.tail.contains("async") {
        throw FallbackProblem(
            folder + "/" + first.file,
            "\(name) throws or is async: a chooser can't be written for it yet",
        )
    }
    imports.formUnion(group.imports.map { "import " + $0 })
    if let home = group.module, home != module { imports.insert("import " + home) }

    var cases: [String] = []
    for form in group.forms {
        var target = String?.some(form)
        var seen: Set<String> = []
        while let asked = target, byForm[asked] == nil, seen.insert(asked).inserted {
            target = group.fallback[asked]
        }
        let function: String
        if let target, byForm[target] != nil {
            function = name + capitalized(target)
        } else if general != nil {
            function = name + "General"
        } else {
            throw FallbackProblem(
                folder + "/" + first.file,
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
    let sources = (screen.versions.map(\.file) + [general].compactMap { $0 }).sorted()
        .joined(separator: ", ")
    parts.append(
        """
        /// \(name), as the form now has it. From \(sources).\n\(shape.prefix)func \
        \(name)(\(shape.parameters))\(shape.tail) {\n    switch \(group.current) {\n
        """
            + cases.joined(separator: "\n") + "\n    }\n}\n"
    )
    return parts.joined(separator: "\n")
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
