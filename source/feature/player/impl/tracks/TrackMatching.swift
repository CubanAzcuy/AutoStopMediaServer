import FeaturePlayerApi

/// The languages a server names with three letters where a player says two ("eng" and "en"), both
/// of the three letter forms.
private let shortLanguages: [String: String] = [
    "ara": "ar", "bel": "be", "ben": "bn", "bos": "bs", "bul": "bg", "cat": "ca", "ces": "cs",
    "cze": "cs", "cym": "cy", "wel": "cy",
    "chi": "zh", "zho": "zh", "dan": "da", "deu": "de", "ger": "de", "ell": "el", "gre": "el",
    "eng": "en", "est": "et", "eus": "eu",
    "baq": "eu", "fas": "fa", "per": "fa", "fin": "fi", "fra": "fr", "fre": "fr", "gle": "ga",
    "glg": "gl", "heb": "he", "hin": "hi",
    "hrv": "hr", "hun": "hu", "hye": "hy", "arm": "hy", "ind": "id", "isl": "is", "ice": "is",
    "ita": "it", "jpn": "ja", "kat": "ka",
    "geo": "ka", "kan": "kn", "kaz": "kk", "kor": "ko", "lav": "lv", "lit": "lt", "mal": "ml",
    "mar": "mr", "mkd": "mk", "mac": "mk",
    "msa": "ms", "may": "ms", "mya": "my", "bur": "my", "nld": "nl", "dut": "nl", "nor": "no",
    "nob": "nb", "nno": "nn", "pan": "pa",
    "pol": "pl", "por": "pt", "ron": "ro", "rum": "ro", "rus": "ru", "slk": "sk", "slo": "sk",
    "slv": "sl", "spa": "es", "sqi": "sq",
    "alb": "sq", "srp": "sr", "swa": "sw", "swe": "sv", "tam": "ta", "tel": "te", "tgl": "tl",
    "tha": "th", "tur": "tr", "ukr": "uk",
    "urd": "ur", "vie": "vi",
]

/// The names servers (Jellyfin, Plex) and players give one format.
private let codecNames: [String: String] = [
    "srt": "subrip", "vtt": "webvtt", "ssa": "ass", "pgs": "pgs", "pgssub": "pgs",
    "hdmv_pgs_subtitle": "pgs", "vobsub": "vobsub",
    "dvdsub": "vobsub", "dvd_subtitle": "vobsub", "dvbsub": "dvbsub", "dvb_subtitle": "dvbsub",
    "dca": "dts", "dtshd": "dts", "dts-hd": "dts",
]

/// Android's players number a file's tracks from 1 where the server counts from 0; Apple's count as
/// the server does.
#if os(Android)
let platformFileIdOffset = 1
/// Media3 reads the default and forced marks only from Matroska files, so they are never gone by.
let platformTrustsTrackFlags = false
#else
let platformFileIdOffset = 0
let platformTrustsTrackFlags = true
#endif

/// One form for a language however it is written ("eng", "en", "en-US" are all "en"); nil for none
/// or unknown.
func languageKey(_ language: String?) -> String? {
    guard let first = language?.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first
    else { return nil }
    let code = String(first)
    if code == "und" { return nil }
    return shortLanguages[code] ?? code
}

/// One form for a codec however it is named; nil for none, or for a type the player couldn't name.
func codecKey(_ codec: String?) -> String? {
    guard let name = codec?.lowercased(), !name.isEmpty, !name.contains("/") else { return nil }
    return codecNames[name] ?? name
}

/// Which of the player's `tracks` (all of one kind, in the file's order) is which of the file's
/// `files` (the same kind, in the server's order): the file's place to the player's track. A file's
/// track the player doesn't list has none.
///
/// A separate file only answers to a separate file. Then by language (and "forced"), codec and
/// channels; among those that are alike by the track's own name, then by its number in the file,
/// then in order. Tracks with no language to go by come last.
func matchTracks(
    _ files: [FileTrack],
    _ tracks: [VideoEngineTrack],
    fileIdOffset: Int = platformFileIdOffset,
    trustsFlags: Bool = platformTrustsTrackFlags,
) -> [Int: VideoEngineTrack] {
    var matcher = TrackMatcher(
        files: files,
        tracks: tracks,
        fileIdOffset: fileIdOffset,
        trustsFlags: trustsFlags,
    )
    let languages = Set(files.compactMap { languageKey($0.language) })
    for language in languages {
        for external in [false, true] {
            matcher.matchLanguage(language, external: external)
        }
    }
    matcher.matchUnknownLanguages()
    return matcher.matched.mapValues { tracks[$0] }
}

/// The matching as it goes: which of the file's places has which of the player's tracks, and which
/// tracks are still free.
private struct TrackMatcher {
    let files: [FileTrack]
    let tracks: [VideoEngineTrack]
    let fileIdOffset: Int
    let trustsFlags: Bool
    let forcedIsSaid: Bool
    var matched: [Int: Int] = [:]
    var free: [Int]

    init(files: [FileTrack], tracks: [VideoEngineTrack], fileIdOffset: Int, trustsFlags: Bool) {
        self.files = files
        self.tracks = tracks
        self.fileIdOffset = fileIdOffset
        self.trustsFlags = trustsFlags
        forcedIsSaid = tracks.contains { saysForced($0, trustsFlags: trustsFlags) }
        free = Array(tracks.indices)
    }

    mutating func matchLanguage(_ language: String, external: Bool) {
        for forced in [false, true] {
            let places = files.indices.filter {
                matched[$0] == nil && files[$0].isExternal == external
                    && languageKey(files[$0].language) == language
                    && (!forcedIsSaid || files[$0].isForced == forced)
            }
            let candidates = free.filter {
                tracks[$0].isExternal == external && languageKey(tracks[$0].language) == language
                    && (!forcedIsSaid
                        || saysForced(tracks[$0], trustsFlags: trustsFlags) == forced)
            }
            matchAlike(places, candidates)
            if !forcedIsSaid { break }
        }
    }

    /// Within one language: first those whose codec and channels agree, then what is left.
    private mutating func matchAlike(_ places: [Int], _ candidates: [Int]) {
        for place in places
        where matched[place] == nil
            && (codecKey(files[place].codec) != nil || files[place].channels != nil)
        {
            let file = files[place]
            let alikePlaces = places.filter {
                matched[$0] == nil && codecKey(files[$0].codec) == codecKey(file.codec)
                    && files[$0].channels == file.channels
            }
            let alike = candidates.filter { free.contains($0) && isAlike(file, tracks[$0]) }
            if !alike.isEmpty { resolve(alikePlaces, alike) }
        }
        resolve(places.filter { matched[$0] == nil }, candidates.filter { free.contains($0) })
    }

    /// Everything known of the file's track is known of the player's, and the same.
    private func isAlike(_ file: FileTrack, _ track: VideoEngineTrack) -> Bool {
        if let codec = codecKey(file.codec), codec != codecKey(track.codec) { return false }
        if let channels = file.channels, channels != track.channels { return false }
        return true
    }

    /// Both say what they are, and it differs.
    private func contradicts(_ file: FileTrack, _ track: VideoEngineTrack) -> Bool {
        if let first = codecKey(file.codec), let second = codecKey(track.codec), first != second {
            return true
        }
        if let channels = file.channels, track.channels > 0, channels != track.channels {
            return true
        }
        return false
    }

    /// Tracks that can't be told apart by what they are: by name, then by number, then in order.
    private mutating func resolve(_ places: [Int], _ candidates: [Int]) {
        if places.isEmpty || candidates.isEmpty { return }
        for place in places {
            guard let title = files[place].title?.lowercased(), !title.isEmpty else { continue }
            // A name two tracks share ("English") says nothing about which is which.
            if places.filter({ files[$0].title?.lowercased() == title }).count > 1 { continue }
            let named = candidates.filter {
                free.contains($0) && tracks[$0].label.lowercased() == title
            }
            if named.count == 1 { take(named[0], for: place) }
        }
        // The number only helps where order can't: some are missing, or the player counts as the
        // server does.
        if fileIdOffset == 0 || places.count != candidates.count {
            for place in places where matched[place] == nil {
                guard let index = files[place].index else { continue }
                if let numbered = candidates.first(where: {
                    free.contains($0) && tracks[$0].fileID == String(index + fileIdOffset)
                }) {
                    take(numbered, for: place)
                }
            }
        }
        inOrder(places.filter { matched[$0] == nil }, candidates.filter { free.contains($0) })
    }

    /// Pairs `places` with `candidates` in order. With fewer in the player, the picture subtitles
    /// are taken to be the ones it left out, and a track isn't given one that says it is something
    /// else; with fewer still, those past the end share its last one.
    private mutating func inOrder(_ places: [Int], _ candidates: [Int]) {
        if candidates.isEmpty { return }
        let listed =
            candidates.count < places.count ? places.filter { !files[$0].isPicture } : places
        let allListed = listed.count == candidates.count
        var shared: [Int] = []
        for place in listed {
            let fits = candidates.filter { allListed || !contradicts(files[place], tracks[$0]) }
            if let next = fits.first(where: { !shared.contains($0) }) ?? fits.last {
                shared.append(next)
                take(next, for: place)
            }
        }
    }

    /// What has no language on one side or the other: by name, else in order.
    mutating func matchUnknownLanguages() {
        for place in files.indices where matched[place] == nil {
            guard let title = files[place].title?.lowercased(), !title.isEmpty else { continue }
            if files.filter({ $0.title?.lowercased() == title }).count > 1 { continue }
            let named = free.filter {
                tracks[$0].isExternal == files[place].isExternal
                    && tracks[$0].label.lowercased() == title
                    && (languageKey(files[place].language) == nil
                        || languageKey(tracks[$0].language) == nil)
            }
            if named.count == 1 { take(named[0], for: place) }
        }
        let places = files.indices.filter {
            matched[$0] == nil && !(files[$0].isPicture && tracks.count < files.count)
        }
        for place in places {
            let next = free.first {
                tracks[$0].isExternal == files[place].isExternal
                    && (languageKey(files[place].language) == nil
                        || languageKey(tracks[$0].language) == nil)
                    && !contradicts(files[place], tracks[$0])
            }
            if let next { take(next, for: place) }
        }
    }

    private mutating func take(_ index: Int, for place: Int) {
        matched[place] = index
        free.removeAll { $0 == index }
    }
}

private func saysForced(_ track: VideoEngineTrack, trustsFlags: Bool) -> Bool {
    track.label.lowercased().contains("forced") || (trustsFlags && track.isForced)
}
