/// An http(s) address's scheme, host and port. Nil for anything that could be read two ways (user
/// info, backslashes, spaces).
struct ServerOrigin: Equatable, Sendable {
    var scheme: String
    var host: String
    var port: Int

    init?(url: String) {
        guard !url.contains(where: { $0.isWhitespace || $0 == "\\" }),
            let colon = url.firstIndex(of: ":")
        else { return nil }
        scheme = url[..<colon].lowercased()
        guard scheme == "http" || scheme == "https", url[colon...].hasPrefix("://") else {
            return nil
        }
        let authority = url[colon...].dropFirst(3).prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        guard !authority.contains("@") else { return nil }
        let afterHost: Substring
        if authority.hasPrefix("[") {
            guard let end = authority.firstIndex(of: "]") else { return nil }
            host = authority[...end].lowercased()
            afterHost = authority[authority.index(after: end)...]
        } else {
            let name = authority.prefix { $0 != ":" }
            host = name.lowercased()
            afterHost = authority.dropFirst(name.count)
        }
        guard !host.isEmpty else { return nil }
        let usualPort = scheme == "https" ? 443 : 80
        if afterHost.isEmpty || afterHost == ":" {
            port = usualPort
        } else {
            guard afterHost.hasPrefix(":"), let number = Int(afterHost.dropFirst()),
                (1...65535).contains(number)
            else { return nil }
            port = number
        }
    }
}
