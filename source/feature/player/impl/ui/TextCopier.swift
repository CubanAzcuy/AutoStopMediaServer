/// Puts text on the clipboard, where the platform lets the player do that (`platformTextCopier`).
protocol TextCopier {
    func copy(_ text: String, done: @escaping (Bool) -> Void)
}
