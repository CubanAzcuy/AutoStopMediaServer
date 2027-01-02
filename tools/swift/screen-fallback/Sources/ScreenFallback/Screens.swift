/// One version of a screen for a form: the file, and the platform whose own it is (nil: every
/// platform's).
struct FormVersion: Equatable {
    var form: String
    var file: String
    var platform: String?
}

/// A screen that has a version for at least one form: `folder/Name.swift` is the general one, if it
/// is there.
struct FormedScreen: Equatable {
    var folder: String
    var name: String
    var versions: [FormVersion]
}

/// The screens with form versions among `files`: `D/<form>/Name<Form>.swift` and
/// `D/<form>/<platform>/Name<Form>.swift` are versions of the screen `Name` in `D`.
func formedScreens(in files: [String], settings: Settings) -> [FormedScreen] {
    var screens: [String: FormedScreen] = [:]
    for file in files {
        var (folder, name) = split(file)
        var platform: String?
        if settings.platforms.contains(split(folder).name) {
            platform = split(folder).name
            folder = split(folder).folder
        }
        let form = split(folder).name
        let ending = capitalized(form) + ".swift"
        guard settings.forms.contains(form), name.hasSuffix(ending), name.count > ending.count
        else { continue }
        name = String(name.dropLast(ending.count))
        folder = split(folder).folder
        screens[
            joined(folder, name),
            default: FormedScreen(folder: folder, name: name, versions: []),
        ]
        .versions.append(FormVersion(form: form, file: file, platform: platform))
    }
    return screens.values.sorted { joined($0.folder, $0.name) < joined($1.folder, $1.name) }
}

/// The files of `files` that are not compiled on each platform, because a more specific file
/// replaces them there:
///   `D/<platform>/X.swift` replaces `D/X.swift`                the platform's own version of a
///   file
///   a form version of `X` in `D` that the platform compiles     replaces the general `D/X.swift`
///   (and the platform's own general):
///                                                               the chooser calls a copy of it, as
///                                                               `XGeneral`
/// Sorted, by platform; a platform with none is left out.
public func replacedFiles(in files: [String], settings: Settings) -> [String: [String]] {
    let all = Set(files)
    var replaced: [String: Set<String>] = [:]
    for file in files {
        let (folder, name) = split(file)
        let (above, platform) = split(folder)
        if settings.platforms.contains(platform), all.contains(joined(above, name)) {
            replaced[platform, default: []].insert(joined(above, name))
        }
    }
    for screen in formedScreens(in: files, settings: settings) {
        let general = joined(screen.folder, screen.name + ".swift")
        for platform in settings.platforms
        where screen.versions.contains(where: { $0.platform == nil || $0.platform == platform }) {
            for file in [
                general, joined(joined(screen.folder, platform), screen.name + ".swift"),
            ] where all.contains(file) {
                replaced[platform, default: []].insert(file)
            }
        }
    }
    return replaced.mapValues { $0.sorted() }
}
