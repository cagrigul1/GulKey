enum TranslationRoute: Equatable, Sendable {
    case unchanged
    case cloud
    case unsupported

    static let languageCodes: Set<String> = ["tr", "en", "ru", "fa", "kmr", "ckb"]

    static func resolve(from source: String, to target: String) -> Self {
        guard languageCodes.contains(target), source == "auto" || languageCodes.contains(source) else {
            return .unsupported
        }
        return source == target ? .unchanged : .cloud
    }
}
