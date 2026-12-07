package gives.robert.lgtv.feature.settings.impl

import com.mikepenz.aboutlibraries.Libs

/**
 * Art the app uses. Add an entry here for every image, icon or sound that needs credit.
 *
 * Free Vecteezy downloads must credit "Vecteezy.com" and link to vecteezy.com where possible.
 */
val ArtCredits: List<Credit> = listOf(
    Credit(
        name = "Gear Digital Arts",
        detail = "Vecteezy.com · Free License",
        url = "https://www.vecteezy.com",
        notice = VECTEEZY_FREE_LICENSE,
    ),
    Credit(
        name = "Jellyfin icon",
        detail = "Jellyfin contributors · CC BY-SA 4.0",
        url = "https://jellyfin.org",
        notice = "The Jellyfin icon is part of the Jellyfin project. All copyright belongs to the Jellyfin " +
            "contributors.\n\nLicensed under the Creative Commons Attribution-ShareAlike 4.0 International " +
            "License: https://creativecommons.org/licenses/by-sa/4.0/\n\nConverted from SVG to an Android " +
            "vector drawable, unchanged otherwise. The converted file is shared under the same license.",
    ),
    Credit(
        name = "Common Sense Media",
        detail = "Common Sense Media · Ratings, reviews and trademark",
        url = "https://www.commonsensemedia.org",
        notice = "Age ratings, reviews and parents' guides are from Common Sense Media " +
            "(commonsensemedia.org), read from its public review pages. The ring-and-check mark beside " +
            "an age is drawn after Common Sense Media's logo, to show where the age comes from (in red, " +
            "when the age is one you set yourself). Common Sense Media and its logo are trademarks of " +
            "Common Sense Media. This app is not affiliated with or endorsed by Common Sense Media.",
    ),
    Credit(
        name = "Material icons",
        detail = "Google · Apache 2.0",
        url = "https://fonts.google.com/icons",
        notice = "The play, rewind, fast-forward, restart, info, audio, subtitles, video, trailer, stream, " +
            "watched, favourite and lock icons are Material icons by Google, converted to Android vector " +
            "drawables.\n\nLicensed under the Apache License, Version 2.0: " +
            "https://www.apache.org/licenses/LICENSE-2.0",
    ),
    Credit(
        name = "Plex logo",
        detail = "Plex, Inc. · Trademark",
        url = "https://www.plex.tv",
        notice = "Plex and the Plex chevron logo are trademarks of Plex, Inc. They are used here only to " +
            "identify Plex servers. This app is not affiliated with or endorsed by Plex, Inc.",
    ),
)

private const val VECTEEZY_FREE_LICENSE =
    "Art from Vecteezy.com, used under the Vecteezy Free License.\n\n" +
        "The Free License requires attribution to the author, given by crediting \"Vecteezy.com\" " +
        "and linking to vecteezy.com where possible."

/**
 * One line on the Attributions page: something the app uses that someone else made.
 * [detail] is a short second line (author, version, license name). [url] is shown as text, since
 * links can't be opened on a TV. [notice] is the license or attribution text shown beside the list.
 */
data class Credit(
    val name: String,
    val detail: String,
    val url: String?,
    val notice: String,
)

/**
 * Open source the app uses that isn't a Gradle dependency, so AboutLibraries can't find it: the
 * native code built into the app, and the model it downloads.
 */
val NativeCredits: List<Credit> = listOf(
    Credit(
        name = "llama.cpp",
        detail = "The ggml authors · MIT",
        url = "https://github.com/ggml-org/llama.cpp",
        notice = "MIT License\n\nCopyright (c) 2023-2026 The ggml authors\n\n" +
            "Permission is hereby granted, free of charge, to any person obtaining a copy of this software " +
            "and associated documentation files (the \"Software\"), to deal in the Software without " +
            "restriction, including without limitation the rights to use, copy, modify, merge, publish, " +
            "distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the " +
            "Software is furnished to do so, subject to the following conditions:\n\n" +
            "The above copyright notice and this permission notice shall be included in all copies or " +
            "substantial portions of the Software.\n\n" +
            "THE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING " +
            "BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND " +
            "NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, " +
            "DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, " +
            "OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.",
    ),
    Credit(
        name = "Gemma 3 1B (GGUF)",
        detail = "Google · Gemma Terms of Use",
        url = "https://ai.google.dev/gemma/terms",
        notice = "The on-device model is Gemma 3 1B by Google, downloaded on first use as a GGUF " +
            "quantisation (bartowski/google_gemma-3-1b-it-GGUF on Hugging Face). Gemma is provided under " +
            "and subject to the Gemma Terms of Use found at ai.google.dev/gemma/terms.",
    ),
)

/**
 * Turns the AboutLibraries JSON, generated at build time from the app's dependencies, into
 * credits, with [NativeCredits] added, sorted by name. The notice is the full text of each
 * license the library uses.
 */
fun openSourceCredits(json: String): List<Credit> =
    Libs.Builder().withJson(json).build().libraries
        .map { lib ->
            val licenses = lib.licenses.toList()
            Credit(
                name = lib.name,
                detail = listOfNotNull(
                    lib.artifactVersion,
                    licenses.joinToString { it.spdxId ?: it.name }.ifEmpty { null },
                ).joinToString(" · "),
                url = lib.website ?: lib.scm?.url,
                notice = licenses
                    .joinToString("\n\n─────────\n\n") { license ->
                        license.licenseContent?.takeIf { it.isNotBlank() }
                            ?: "${license.name}\n${license.url.orEmpty()}"
                    }
                    .ifEmpty { "No license was published with this library." },
            )
        }
        .plus(NativeCredits)
        .sortedBy { it.name.lowercase() }
