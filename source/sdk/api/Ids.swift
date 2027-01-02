extension String {
    /// This id as a UUID's usual text (lowercase, 8-4-4-4-12). Throws if it isn't a UUID written that way; inside a server call that comes back
    /// as an error, not a crash.
    public func toUUIDString() throws -> String {
        let groups = split(separator: "-", omittingEmptySubsequences: false)
        let isUUID =
            groups.map(\.count) == String.uuidGroupLengths
            && groups.allSatisfy { group in group.allSatisfy(\.isHexDigit) }
        guard isUUID else { throw ApiError.invalidResponse(cause: "not a UUID: \(self)") }
        return lowercased()
    }

    private static var uuidGroupLengths: [Int] { [8, 4, 4, 4, 12] }
}
