import SwiftMultiplatform

/// The names the shared code asks for by. A browser downloads no font from elsewhere: a family with
/// no file in the app is used if the reader's computer has it.
struct GoogleFont {
    let name: String
    init(_ name: String) { self.name = name }
}

extension Font {
    init(googleFont: GoogleFont, weight: FontWeight) { self.init(googleFont.name, weight: weight) }
}
