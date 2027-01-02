import Foundation
import ScreenFallback

// screen-fallback refresh  --package DIR      writes the list of replaced files into DIR/Package.swift
// screen-fallback check    --package DIR      fails when that list is not what the sources say
// screen-fallback choosers --package DIR --module NAME --folder DIR --output DIR [compiled files…]
//                                             checks the same, and writes the module's form
//                                             choosers; the plugin runs this
// The settings are DIR/screen-fallback.json.

let usage =
    "usage: screen-fallback refresh|check|choosers --package DIR [--module NAME --folder DIR --output DIR files…]"

func fail(_ words: String) -> Never {
    FileHandle.standardError.write(Data((words + "\n").utf8))
    exit(1)
}

var options: [String: String] = [:]
var files: [String] = []
var arguments = Array(CommandLine.arguments.dropFirst())
guard !arguments.isEmpty else { fail(usage) }
let command = arguments.removeFirst()
while !arguments.isEmpty {
    let word = arguments.removeFirst()
    if word.hasPrefix("--") {
        guard !arguments.isEmpty else { fail(usage) }
        options[String(word.dropFirst(2))] = arguments.removeFirst()
    } else {
        files.append(word)
    }
}
guard let package = options["package"] else { fail(usage) }

do {
    let settings = try Settings.read(package + "/screen-fallback.json")
    let manifestFile = package + "/Package.swift"
    switch command {
        case "refresh":
            let manifest = try String(contentsOfFile: manifestFile, encoding: .utf8)
            if let next = try refreshed(
                manifest: manifest,
                replaced: replacedFiles(package: package, settings: settings),
                file: manifestFile,
            ) {
                try next.write(toFile: manifestFile, atomically: true, encoding: .utf8)
                print("screen-fallback: Package.swift's list of replaced files is rewritten")
            }
        case "check":
            try checkManifest(package: package, settings: settings)
        case "choosers":
            guard let module = options["module"], let folder = options["folder"],
                let output = options["output"]
            else { fail(usage) }
            try checkManifest(package: package, settings: settings)
            let compiled = files.map {
                $0.hasPrefix(folder + "/") ? String($0.dropFirst(folder.count + 1)) : $0
            }
            let written = try choosers(
                module: module,
                folder: folder,
                compiled: compiled,
                settings: settings,
            )
            for (name, text) in written.generals.merging(
                [choosersFileName: written.choosers],
                uniquingKeysWith: { first, _ in first },
            ) {
                try text.write(toFile: output + "/" + name, atomically: true, encoding: .utf8)
            }
        default:
            fail(usage)
    }
} catch let problem as FallbackProblem {
    fail(problem.description)
} catch {
    fail("screen-fallback: \(error)")
}
