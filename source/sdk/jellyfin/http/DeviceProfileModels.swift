// The device profile: what a player says it can play, as Jellyfin takes it.

struct DeviceProfile: Encodable, Sendable {
    var name: String
    var maxStreamingBitrate: Int
    var maxStaticBitrate: Int
    var directPlayProfiles: [DirectPlayProfile]
    var transcodingProfiles: [TranscodingProfile]
    var codecProfiles: [CodecProfile]
    var subtitleProfiles: [SubtitleProfile]
    var responseProfiles: [ResponseProfile] = []

    enum CodingKeys: String, CodingKey {
        case name = "Name"
        case maxStreamingBitrate = "MaxStreamingBitrate"
        case maxStaticBitrate = "MaxStaticBitrate"
        case directPlayProfiles = "DirectPlayProfiles"
        case transcodingProfiles = "TranscodingProfiles"
        case codecProfiles = "CodecProfiles"
        case subtitleProfiles = "SubtitleProfiles"
        case responseProfiles = "ResponseProfiles"
    }
}

struct DirectPlayProfile: Encodable, Sendable {
    var type: String
    var container: String
    var videoCodec: String
    var audioCodec: String

    enum CodingKeys: String, CodingKey {
        case type = "Type"
        case container = "Container"
        case videoCodec = "VideoCodec"
        case audioCodec = "AudioCodec"
    }
}

struct TranscodingProfile: Encodable, Sendable {
    var type: String
    var context: String
    var streamingProtocol: String
    var container: String
    var videoCodec: String
    var audioCodec: String
    var maxAudioChannels: String
    /// Limits on what has to be encoded anew for the sake of the picture; a picture that is copied
    /// is left alone.
    var conditions: [ProfileCondition] = []
    /// When the profile counts at all.
    var applyConditions: [ProfileCondition] = []
    var minSegments: String? = nil
    var breakOnNonKeyFrames: Bool? = nil

    enum CodingKeys: String, CodingKey {
        case applyConditions = "ApplyConditions"
        case minSegments = "MinSegments"
        case breakOnNonKeyFrames = "BreakOnNonKeyFrames"
        case type = "Type"
        case context = "Context"
        case streamingProtocol = "Protocol"
        case container = "Container"
        case videoCodec = "VideoCodec"
        case audioCodec = "AudioCodec"
        case maxAudioChannels = "MaxAudioChannels"
        case conditions = "Conditions"
    }
}

struct CodecProfile: Encodable, Sendable {
    var type: String
    /// Nil: every codec.
    var codec: String?
    var conditions: [ProfileCondition]
    var applyConditions: [ProfileCondition] = []

    enum CodingKeys: String, CodingKey {
        case type = "Type"
        case codec = "Codec"
        case conditions = "Conditions"
        case applyConditions = "ApplyConditions"
    }
}

struct ProfileCondition: Encodable, Equatable, Sendable {
    var condition: String
    var property: String
    var value: String
    var isRequired = false

    enum CodingKeys: String, CodingKey {
        case condition = "Condition"
        case property = "Property"
        case value = "Value"
        case isRequired = "IsRequired"
    }
}

struct ResponseProfile: Encodable, Sendable {
    var type: String
    var container: String
    var mimeType: String

    enum CodingKeys: String, CodingKey {
        case type = "Type"
        case container = "Container"
        case mimeType = "MimeType"
    }
}

struct SubtitleProfile: Encodable, Sendable {
    var format: String
    var method: String

    enum CodingKeys: String, CodingKey {
        case format = "Format"
        case method = "Method"
    }
}
