/// A sign-in code with room between its characters, to read across a room: `K 7 Q 2 M 9`.
public func spacedOut(_ code: String) -> String { code.map(String.init).joined(separator: " ") }
