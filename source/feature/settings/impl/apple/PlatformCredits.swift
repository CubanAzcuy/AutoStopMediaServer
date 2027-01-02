// swiftlint:disable line_length - license and credit texts, kept as their authors wrote them
/// What only the Apple builds have: the player and what it decodes with.
let platformCredits: [Credit] = [
    Credit(
        name: "AetherEngine",
        detail: "LGPL 3.0 with App Store exception",
        url: "https://github.com/superuser404notfound/AetherEngine",
        notice: LicenseTexts.aetherEngine,
    ),
    Credit(
        name: "FFmpeg",
        detail: "LGPL 2.1 or later",
        url: "https://github.com/superuser404notfound/FFmpegBuild",
        notice:
            "Built by FFmpegBuild without GPL or version 3 parts, with a few local patches; the sources, patches and build script "
            + "are at the address above.\n\n" + LicenseTexts.lgpl21,
    ),
    Credit(
        name: "dav1d",
        detail: "BSD 2-Clause",
        url: "https://code.videolan.org/videolan/dav1d",
        notice: LicenseTexts.dav1d,
    ),
    Credit(
        name: "zimg",
        detail: "WTFPL",
        url: "https://github.com/sekrit-twc/zimg",
        notice: LicenseTexts.zimg,
    ),
    Credit(
        name: "libzvbi",
        detail: "LGPL 2.0 or later; ure.c MIT",
        url: "https://github.com/zapping-vbi/zvbi",
        notice:
            "Built by FFmpegBuild with its GPL files removed; the change is published in its build script.\n\n"
            + LicenseTexts.zvbiUre + "\n\n" + LicenseTexts.lgpl21,
    ),
    Credit(
        name: "libdovi",
        detail: "MIT",
        url: "https://github.com/superuser404notfound/LibDovi",
        notice: LicenseTexts.libDovi,
    ),
]
