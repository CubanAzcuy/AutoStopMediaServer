// MARK: - The device profile

struct DeviceProfile: Encodable, Sendable {
    var name: String
    var maxStreamingBitrate: Int
    var maxStaticBitrate: Int
    var directPlayProfiles: [DirectPlayProfile]
    var transcodingProfiles: [TranscodingProfile]
    var codecProfiles: [CodecProfile]
    var subtitleProfiles: [SubtitleProfile]

    enum CodingKeys: String, CodingKey {
        case name = "Name", maxStreamingBitrate = "MaxStreamingBitrate", maxStaticBitrate = "MaxStaticBitrate"
        case directPlayProfiles = "DirectPlayProfiles", transcodingProfiles = "TranscodingProfiles", codecProfiles = "CodecProfiles"
        case subtitleProfiles = "SubtitleProfiles"
    }
}

struct DirectPlayProfile: Encodable, Sendable {
    var type: String
    var container: String
    var videoCodec: String
    var audioCodec: String

    enum CodingKeys: String, CodingKey {
        case type = "Type", container = "Container", videoCodec = "VideoCodec", audioCodec = "AudioCodec"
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

    enum CodingKeys: String, CodingKey {
        case type = "Type", context = "Context", streamingProtocol = "Protocol", container = "Container", videoCodec = "VideoCodec"
        case audioCodec = "AudioCodec", maxAudioChannels = "MaxAudioChannels"
    }
}

struct CodecProfile: Encodable, Sendable {
    var type: String
    var codec: String
    var conditions: [ProfileCondition]
    var applyConditions: [ProfileCondition] = []

    enum CodingKeys: String, CodingKey {
        case type = "Type", codec = "Codec", conditions = "Conditions", applyConditions = "ApplyConditions"
    }
}

struct ProfileCondition: Encodable, Equatable, Sendable {
    var condition: String
    var property: String
    var value: String
    var isRequired = false

    enum CodingKeys: String, CodingKey {
        case condition = "Condition", property = "Property", value = "Value", isRequired = "IsRequired"
    }
}

struct SubtitleProfile: Encodable, Sendable {
    var format: String
    var method: String

    enum CodingKeys: String, CodingKey {
        case format = "Format", method = "Method"
    }
}
