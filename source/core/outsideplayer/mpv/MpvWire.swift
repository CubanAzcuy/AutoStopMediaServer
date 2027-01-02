import Foundation

// mpv's control channel: one line of JSON each way. Nothing here starts mpv or opens a channel.

/// One word of a command.
enum MpvArgument: Equatable {
    case text(String)
    case number(Double)
    case whole(Int)
    case flag(Bool)
    case list([String])

    fileprivate var json: Any {
        switch self {
            case .text(let text): text
            case .number(let number): number
            case .whole(let whole): whole
            case .flag(let flag): flag
            case .list(let list): list
        }
    }
}

/// A command for mpv. `id` comes back with its answer.
struct MpvCommand: Equatable {
    var id: Int
    var arguments: [MpvArgument]

    /// The line that goes over the channel. It can hold the sign-in headers: it goes nowhere else.
    var line: String {
        let whole: [String: Any] = ["command": arguments.map(\.json), "request_id": id]
        let bytes =
            (try? JSONSerialization.data(withJSONObject: whole, options: [.sortedKeys])) ?? Data()
        return String(decoding: bytes, as: UTF8.self)
    }

    /// The command's name, for telling commands apart without what they carry.
    var name: String {
        if case .text(let name) = arguments.first { return name }
        return ""
    }
}

/// A track as mpv lists it.
struct MpvTrack: Equatable {
    var id: Int
    /// "video", "audio" or "sub".
    var type: String
    var language = ""
    var title = ""
    var codec = ""
    var channels = 0
    var selected = false
    var isDefault = false
    var forced = false
    var external = false
    /// Its number in the file, when mpv says.
    var fileIndex: Int?
}

enum MpvProperty: Equatable {
    case none
    case flag(Bool)
    case number(Double)
    case text(String)
    case tracks([MpvTrack])
}

/// What mpv says.
enum MpvMessage: Equatable {
    /// The answer to the command `id`. `error` nil: it was done. `entry`: the playlist entry a
    /// `loadfile` made.
    case reply(id: Int, error: String?, entry: Int?)
    /// `entry`: the playlist entry it is about; `reason` and `error`: why a file ended.
    case event(String, entry: Int?, reason: String?, error: String?)
    case property(String, MpvProperty)
}

/// Nil for a line that is not one of mpv's.
func mpvMessage(_ line: String) -> MpvMessage? {
    guard let whole = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
    else { return nil }
    if let event = whole["event"] as? String {
        if event == "property-change", let name = whole["name"] as? String {
            return .property(name, mpvProperty(name, whole["data"]))
        }
        return .event(
            event,
            entry: whole["playlist_entry_id"] as? Int,
            reason: whole["reason"] as? String,
            error: whole["file_error"] as? String,
        )
    }
    if let id = whole["request_id"] as? Int, let error = whole["error"] as? String {
        let entry = (whole["data"] as? [String: Any])?["playlist_entry_id"] as? Int
        return .reply(id: id, error: error == "success" ? nil : error, entry: entry)
    }
    return nil
}

/// The properties mpv sends as true or false. JSON's true is also a number to Foundation, and
/// Linux's Foundation has no CFBoolean to tell the two apart, so a property is a flag by its name.
private let mpvFlags: Set<String> = [
    "pause", "eof-reached", "paused-for-cache", "seeking", "mute", "idle-active", "core-idle",
]

private func mpvProperty(_ name: String, _ data: Any?) -> MpvProperty {
    if name == "track-list" {
        return .tracks((data as? [[String: Any]] ?? []).compactMap(mpvTrack))
    }
    if let text = data as? String { return .text(text) }
    if mpvFlags.contains(name) { return mpvFlag(data) }
    if let number = data as? NSNumber { return .number(number.doubleValue) }
    if let number = data as? Double { return .number(number) }
    if let number = data as? Int { return .number(Double(number)) }
    return .none
}

private func mpvFlag(_ data: Any?) -> MpvProperty {
    if let flag = data as? Bool { return .flag(flag) }
    if let number = data as? NSNumber { return .flag(number.boolValue) }
    return .none
}

private func mpvTrack(_ fields: [String: Any]) -> MpvTrack? {
    guard let id = fields["id"] as? Int, let type = fields["type"] as? String else { return nil }
    return MpvTrack(
        id: id,
        type: type,
        language: fields["lang"] as? String ?? "",
        title: fields["title"] as? String ?? "",
        codec: fields["codec"] as? String ?? "",
        channels: fields["demux-channel-count"] as? Int ?? 0,
        selected: fields["selected"] as? Bool ?? false,
        isDefault: fields["default"] as? Bool ?? false,
        forced: fields["forced"] as? Bool ?? false,
        external: fields["external"] as? Bool ?? false,
        fileIndex: fields["ff-index"] as? Int,
    )
}
