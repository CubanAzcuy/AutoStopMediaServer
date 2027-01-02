// swiftlint:disable line_length - license and credit texts, kept as their authors wrote them
// Art and software the app uses that someone else made. Add an entry here for every image, icon,
// sound or library that needs credit. The license texts are in LicenseTexts.swift; what only one
// platform's build has is in that platform's folder.

/// One line on the Attributions page. `detail` is a short second line (author, license name). `url`
/// is shown as text, since links can't be opened on a TV. `notice` is the license or attribution
/// text shown beside the list.
public struct Credit: Hashable, Sendable {
    public var name: String
    public var detail: String
    public var url: String?
    public var notice: String

    public init(name: String, detail: String, url: String?, notice: String) {
        self.name = name
        self.detail = detail
        self.url = url
        self.notice = notice
    }
}

private let vecteezyFreeLicense = """
    Art from Vecteezy.com, used under the Vecteezy Free License.

    The Free License requires attribution to the author, given by crediting "Vecteezy.com" and linking to vecteezy.com where possible.
    """

/// Free Vecteezy downloads must credit "Vecteezy.com" and link to vecteezy.com where possible.
public let artCredits: [Credit] = [
    Credit(
        name: "Gear Digital Arts",
        detail: "Vecteezy.com · Free License",
        url: "https://www.vecteezy.com",
        notice: vecteezyFreeLicense,
    ),
    Credit(
        name: "Jellyfin icon",
        detail: "Jellyfin contributors · CC BY-SA 4.0",
        url: "https://jellyfin.org",
        notice: """
            The Jellyfin icon is part of the Jellyfin project. All copyright belongs to the Jellyfin contributors.

            Licensed under the Creative Commons Attribution-ShareAlike 4.0 International License: https://creativecommons.org/licenses/by-sa/4.0/

            Redrawn in Swift from the SVG's paths, unchanged otherwise. The redrawn icon is shared under the same license.
            """,
    ),
    Credit(
        name: "Common Sense Media",
        detail: "Common Sense Media · Ratings, reviews and trademark",
        url: "https://www.commonsensemedia.org",
        notice:
            "Age ratings, reviews and parents' guides are from Common Sense Media (commonsensemedia.org), read from its public review "
            + "pages. The ring-and-check mark beside an age is drawn after Common Sense Media's logo, to show where the age comes from "
            + "(in red, when the age is one you set yourself). Common Sense Media and its logo are trademarks of Common Sense Media. "
            + "This app is not affiliated with or endorsed by Common Sense Media.",
    ),
    Credit(
        name: "Material icons",
        detail: "Google · Apache 2.0",
        url: "https://fonts.google.com/icons",
        notice:
            "The play, rewind, fast-forward, restart, info, audio, subtitles, video, trailer, stream, watched, favourite and lock "
            + "icons are Material icons by Google, drawn from their paths.\n\n"
            + LicenseTexts.apache2,
    ),
    Credit(
        name: "Plex logo",
        detail: "Plex, Inc. · Trademark",
        url: "https://www.plex.tv",
        notice:
            "Plex and the Plex chevron logo are trademarks of Plex, Inc. They are used here only to identify Plex servers. This app "
            + "is not affiliated with or endorsed by Plex, Inc.",
    ),
]

private let swiftMultiplatformNotice = """
    SwiftMultiplatform
    Copyright 2026 The SwiftMultiplatform Authors

    This product includes software developed as part of The Android Open Source Project (AOSP). The Jetpack Compose API designs, algorithms \
    and Kotlin sources translated into Swift are derived from AOSP's Jetpack Compose.

    Molecule, Copyright Square, Inc.: the API of the Molecule module follows it.

    Haze, Copyright 2023 Christopher Banes and the Haze project contributors: its files are translated or copied from version 2.3.0.

    All under the Apache License, Version 2.0.
    """

/// What every platform's build has.
private let sharedCredits: [Credit] = [
    Credit(
        name: "SwiftMultiplatform",
        detail: "Apache 2.0",
        url: "https://github.com/CubanAzcuy/swift-multiplatform",
        notice: swiftMultiplatformNotice + "\n\n" + LicenseTexts.apache2,
    ),
    apacheLibrary("SwiftMultiplatform Navigation", "swift-multiplatform-navigation"),
    apacheLibrary("SwiftMultiplatform HTTP", "swift-multiplatform-http"),
    apacheLibrary("SwiftMultiplatform UDP", "swift-multiplatform-udp"),
    apacheLibrary("SwiftMultiplatform Storage", "swift-multiplatform-storage"),
    apacheLibrary("SwiftMultiplatform Video", "swift-multiplatform-video"),
    apacheLibrary("Tile", "tile"),
    apacheLibrary("GRDB Sq", "grdb-sq"),
    Credit(
        name: "GRDB.swift",
        detail: "MIT",
        url: "https://github.com/groue/GRDB.swift",
        notice: LicenseTexts.grdb,
    ),
    Credit(
        name: "SafeDI",
        detail: "MIT",
        url: "https://github.com/dfed/SafeDI",
        notice: LicenseTexts.safeDI,
    ),
    fontCredit("Anton", LicenseTexts.anton),
    fontCredit("Bebas Neue", LicenseTexts.bebasNeue),
    fontCredit("Figtree", LicenseTexts.figtree),
    fontCredit("Space Grotesk", LicenseTexts.spaceGrotesk),
    fontCredit("Unbounded", LicenseTexts.unbounded),
]

private func apacheLibrary(_ name: String, _ repository: String) -> Credit {
    Credit(
        name: name,
        detail: "Apache 2.0",
        url: "https://github.com/CubanAzcuy/\(repository)",
        notice: LicenseTexts.apache2,
    )
}

private func fontCredit(_ name: String, _ notice: String) -> Credit {
    Credit(
        name: "\(name) font",
        detail: "SIL Open Font License 1.1",
        url: "https://github.com/google/fonts",
        notice: notice,
    )
}

/// The open source in this platform's build, sorted by name ignoring case.
public let openSourceCredits: [Credit] = (sharedCredits + platformCredits)
    .sorted { $0.name.lowercased() < $1.name.lowercased() }
