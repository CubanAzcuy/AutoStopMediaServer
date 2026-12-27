import FeaturePlayerApi

/// The languages a server names with three letters where a player says two ("eng" and "en"), both of the three letter forms.
private let shortLanguages: [String: String] = [
    "ara": "ar", "bel": "be", "ben": "bn", "bos": "bs", "bul": "bg", "cat": "ca", "ces": "cs", "cze": "cs", "cym": "cy", "wel": "cy",
    "chi": "zh", "zho": "zh", "dan": "da", "deu": "de", "ger": "de", "ell": "el", "gre": "el", "eng": "en", "est": "et", "eus": "eu",
    "baq": "eu", "fas": "fa", "per": "fa", "fin": "fi", "fra": "fr", "fre": "fr", "gle": "ga", "glg": "gl", "heb": "he", "hin": "hi",
    "hrv": "hr", "hun": "hu", "hye": "hy", "arm": "hy", "ind": "id", "isl": "is", "ice": "is", "ita": "it", "jpn": "ja", "kat": "ka",
    "geo": "ka", "kan": "kn", "kaz": "kk", "kor": "ko", "lav": "lv", "lit": "lt", "mal": "ml", "mar": "mr", "mkd": "mk", "mac": "mk",
    "msa": "ms", "may": "ms", "mya": "my", "bur": "my", "nld": "nl", "dut": "nl", "nor": "no", "nob": "nb", "nno": "nn", "pan": "pa",
    "pol": "pl", "por": "pt", "ron": "ro", "rum": "ro", "rus": "ru", "slk": "sk", "slo": "sk", "slv": "sl", "spa": "es", "sqi": "sq",
    "alb": "sq", "srp": "sr", "swa": "sw", "swe": "sv", "tam": "ta", "tel": "te", "tgl": "tl", "tha": "th", "tur": "tr", "ukr": "uk",
    "urd": "ur", "vie": "vi",
]

/// One form for a language however it is written ("eng", "en", "en-US" are all "en"); nil for none or unknown.
func languageKey(_ language: String?) -> String? {
    guard let first = language?.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first else { return nil }
    let code = String(first)
    if code == "und" { return nil }
    return shortLanguages[code] ?? code
}

/// Which of the player's `tracks` (all of one kind, in the file's order) is which of the file's `files` (the same kind, in the server's order):
/// the file's place to the player's track. A file's track the player doesn't list has none.
///
/// By the track's own name first; then by language (and "forced", where the player's names say it), in order among those; then, for tracks
/// with no language to go by, in order.
func matchTracks(_ files: [FileTrack], _ tracks: [VideoEngineTrack]) -> [Int: VideoEngineTrack] {
    var matched: [Int: VideoEngineTrack] = [:]
    var free = Array(tracks.indices)
    for (place, file) in files.enumerated() {
        guard let title = file.title?.lowercased(), !title.isEmpty else { continue }
        // A name two tracks share ("English") says nothing about which is which: the language below does.
        if files.filter({ $0.title?.lowercased() == title }).count > 1 { continue }
        let named = free.filter {
            tracks[$0].label.lowercased() == title && sameLanguage(file.language, tracks[$0].language)
        }
        if named.count == 1 {
            matched[place] = tracks[named[0]]
            free.removeAll { $0 == named[0] }
        }
    }
    let forcedIsSaid = tracks.contains { saysForced($0) }
    let languages = Set(files.compactMap { languageKey($0.language) })
    for language in languages {
        for forced in [false, true] {
            let places = files.indices.filter {
                matched[$0] == nil && languageKey(files[$0].language) == language && (!forcedIsSaid || files[$0].isForced == forced)
            }
            let candidates = free.filter { languageKey(tracks[$0].language) == language && (!forcedIsSaid || saysForced(tracks[$0]) == forced) }
            pair(places, candidates, files: files, tracks: tracks, into: &matched)
            free.removeAll { candidates.contains($0) }
            if !forcedIsSaid { break }
        }
    }
    // What has no language on one side or the other, in order.
    let places = files.indices.filter { matched[$0] == nil && !(files[$0].isPicture && tracks.count < files.count) }
    for place in places {
        guard let index = free.first(where: { languageKey(files[place].language) == nil || languageKey(tracks[$0].language) == nil }) else { continue }
        matched[place] = tracks[index]
        free.removeAll { $0 == index }
    }
    return matched
}

/// Pairs the file's tracks at `places` with the player's at `candidates`, both of one language, in order. With fewer in the player, the
/// picture subtitles are taken to be the ones it left out; with fewer still, those past the end share its last one.
private func pair(_ places: [Int], _ candidates: [Int], files: [FileTrack], tracks: [VideoEngineTrack], into matched: inout [Int: VideoEngineTrack]) {
    guard let last = candidates.last else { return }
    let listed = candidates.count < places.count ? places.filter { !files[$0].isPicture } : places
    for (order, place) in listed.enumerated() {
        matched[place] = tracks[order < candidates.count ? candidates[order] : last]
    }
}

private func sameLanguage(_ file: String?, _ player: String) -> Bool {
    guard let wanted = languageKey(file), let found = languageKey(player) else { return true }
    return wanted == found
}

private func saysForced(_ track: VideoEngineTrack) -> Bool { track.label.lowercased().contains("forced") }
