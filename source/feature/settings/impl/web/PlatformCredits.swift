// swiftlint:disable line_length - license and credit texts, kept as their authors wrote them
/// What only the web build has.
let platformCredits: [Credit] = [
    Credit(
        name: "JavaScriptKit",
        detail: "Yuta Saito · MIT",
        url: "https://github.com/swiftwasm/JavaScriptKit",
        notice: """
            MIT License

            Copyright (c) 2020 Yuta Saito

            Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation \
            files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, \
            modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the \
            Software is furnished to do so, subject to the following conditions:

            The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

            THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE \
            WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR \
            COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, \
            ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
            """,
    ),
    Credit(
        name: "browser_wasi_shim",
        detail: "bjorn3 and contributors · MIT or Apache 2.0",
        url: "https://github.com/bjorn3/browser_wasi_shim",
        notice: LicenseTexts.apache2,
    ),
    Credit(
        name: "SwiftMultiplatform Web",
        detail: "Apache 2.0",
        url: "https://github.com/CubanAzcuy/swift-multiplatform-web",
        notice: LicenseTexts.apache2,
    ),
    Credit(
        name: "hls.js",
        detail: "Dailymotion · Apache 2.0",
        url: "https://github.com/video-dev/hls.js",
        notice:
            "Copyright (c) 2017 Dailymotion. src/remux/mp4-generator.js and src/demux/exp-golomb.ts are derived from "
            + "videojs-contrib-hls, Copyright (c) 2013-2015 Brightcove, under the same license.\n\n"
            + LicenseTexts.apache2,
    ),
    Credit(
        name: "Swift runtime and libraries",
        detail: "Apple Inc. and the Swift project · Apache 2.0 with Runtime Library Exception",
        url: "https://swift.org",
        notice: LicenseTexts.apache2,
    ),
]
