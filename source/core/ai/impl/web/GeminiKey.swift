import CoreBasics

/// A web build has no key of its own (see `ServiceKeys`).
var builtGeminiKey: String { webServiceKeys.key(for: .gemini) ?? "" }
