/// A long text in pieces at its empty lines, so a license is drawn a part at a time.
public func paragraphs(of text: String) -> [String] {
    text.split(separator: "\n\n").map(String.init)
}
