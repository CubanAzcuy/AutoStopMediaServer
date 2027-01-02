// swiftlint:disable line_length - license and credit texts, kept as their authors wrote them
/// What only the Linux builds have.
let platformCredits: [Credit] = [
    Credit(
        name: "SwiftMultiplatform Player",
        detail: "Apache 2.0",
        url: "https://github.com/CubanAzcuy/swift-multiplatform-player",
        notice: LicenseTexts.apache2,
    ),
    Credit(
        name: "Swift runtime and libraries",
        detail: "Apple Inc. and the Swift project · Apache 2.0 with Runtime Library Exception",
        url: "https://swift.org",
        notice: LicenseTexts.apache2,
    ),
    Credit(
        name: "Skiko",
        detail: "JetBrains · Apache 2.0",
        url: "https://github.com/JetBrains/skiko",
        notice: LicenseTexts.apache2,
    ),
    Credit(
        name: "Skia",
        detail: "Google · BSD 3-Clause",
        url: "https://skia.org",
        notice:
            "The build of Skia also has HarfBuzz, ICU, FreeType, libpng, libjpeg-turbo, libwebp, zlib and Expat, each under its own "
            + "license.\n\n" + LicenseTexts.skia,
    ),
    Credit(
        name: "SDL",
        detail: "zlib License",
        url: "https://libsdl.org",
        notice: """
            Copyright (C) 1997-2026 Sam Lantinga

            This software is provided 'as-is', without any express or implied warranty. In no event will the authors be held liable for any \
            damages arising from the use of this software.

            Permission is granted to anyone to use this software for any purpose, including commercial applications, and to alter it and \
            redistribute it freely, subject to the following restrictions:

            1. The origin of this software must not be misrepresented; you must not claim that you wrote the original software. If you use \
            this software in a product, an acknowledgment in the product documentation would be appreciated but is not required.
            2. Altered source versions must be plainly marked as such, and must not be misrepresented as being the original software.
            3. This notice may not be removed or altered from any source distribution.
            """,
    ),
    Credit(
        name: "libmpv",
        detail: "mpv contributors · LGPL 2.1 or GPL 2, as your system built it",
        url: "https://mpv.io",
        notice: "The video player is libmpv from your system; it is not part of this app.\n\n"
            + LicenseTexts.lgpl21,
    ),
]
