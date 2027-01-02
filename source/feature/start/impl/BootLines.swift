import CoreUILogic

/// The boot log's lines: the shared loading phrases (`LoadingPhrases`, in English), written as
/// terminal lines, a different six each launch, then a fixed last line.
public enum BootLines {
    public static let last = "// READY."

    public static func pick(phrases: any LoadingPhrases = DefaultLoadingPhrases(), count: Int = 6)
        -> [String]
    {
        phrases.phrases(.english).shuffled().prefix(count).map { "// \($0.uppercased())..." } + [
            last
        ]
    }
}
