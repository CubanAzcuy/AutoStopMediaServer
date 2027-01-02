import CoreBasics
import SdkApi

// Anybody on the network can answer the discovery question, so an answer is read strictly.
private let longestAnswer = 4_096
private let longestId = 128
private let longestName = 64
private let longestAddress = 256
private let addressSchemes: Set<String> = ["http", "https"]
private let portNumbers = 1...65_535

/// A server's answer:
/// `{"Address":"http://192.168.1.20:8096","Id":"...","Name":"Home","EndpointAddress":null}`.
private struct DiscoveryAnswer: Decodable {
    var address: String
    var id: String
    var name: String?

    enum CodingKeys: String, CodingKey {
        case address = "Address"
        case id = "Id"
        case name = "Name"
    }
}

/// The server an answer speaks of; nil where it is no server's answer, or one the app must not
/// follow.
func discoveredServer(_ bytes: [UInt8]) -> DiscoveredServer? {
    guard bytes.count <= longestAnswer,
        let answer = try? JSONDecoder().decode(DiscoveryAnswer.self, from: Data(bytes)),
        !answer.id.isEmpty, answer.id.utf8.count <= longestId,
        !answer.id.unicodeScalars.contains(where: isUnprintable),
        isServerAddress(answer.address)
    else { return nil }
    return DiscoveredServer(id: answer.id, name: shownName(answer.name), address: answer.address)
}

/// An `http` or `https` address with a host, and nothing that would make it read as another one (a
/// user, a query, a space).
private func isServerAddress(_ address: String) -> Bool {
    guard address.utf8.count <= longestAddress,
        !address.unicodeScalars.contains(where: { isUnprintable($0) || $0.properties.isWhitespace }
        ),
        let parts = URLComponents(string: address), let scheme = parts.scheme,
        addressSchemes.contains(scheme.lowercased()),
        let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
        parts.query == nil,
        parts.fragment == nil
    else { return false }
    return parts.port.map { portNumbers.contains($0) } ?? true
}

/// The name on one line and no longer than a row holds; "Jellyfin" where there is none.
private func shownName(_ name: String?) -> String {
    let printable = String(
        String.UnicodeScalarView((name ?? "").unicodeScalars.filter { !isUnprintable($0) })
    )
    let short = String(printable.trimmingCharacters(in: .whitespaces).prefix(longestName))
    return short.isEmpty ? "Jellyfin" : short
}

/// Control characters, line breaks and the marks that turn the reading direction around.
private func isUnprintable(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.properties.generalCategory {
        case .control, .lineSeparator, .paragraphSeparator: true
        default: scalar.properties.isBidiControl
    }
}
