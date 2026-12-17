import Foundation

enum Languages {
    static let turkish = Locale.Language(identifier: "tr")
    static let english = Locale.Language(identifier: "en")
    static let defaultChoices = [turkish, english, Locale.Language(identifier: "ru"),
                                 .init(identifier: "fa"), .init(identifier: "kmr-Latn"), .init(identifier: "ckb-Arab")]

    static func code(_ language: Locale.Language) -> String { language.languageCode?.identifier ?? "" }
    static func identifier(_ language: Locale.Language) -> String { language.maximalIdentifier }
    static func matches(_ lhs: Locale.Language, _ rhs: Locale.Language) -> Bool { code(lhs) == code(rhs) }

    static func name(_ language: Locale.Language) -> String {
        switch code(language) {
        case "tr": return "Türkçe"
        case "en": return "İngilizce"
        case "ru": return "Rusça"
        case "fa": return "Farsça"
        case "kmr": return "Kurmancî"
        case "ckb": return "Soranî"
        default: return identifier(language)
        }
    }
}

@MainActor
func translateMessage(
    _ text: String, from source: Locale.Language?, to target: Locale.Language, allowsCloudAccess: Bool
) async throws -> CloudTranslation.Result {
    guard allowsCloudAccess else { throw CloudTranslation.Failure.fullAccess }
    let service = URL(string: "https://gulkey.expo.app/translate")!
    let previewToken = "GULKEY_PREVIEW_TOKEN_PLACEHOLDER"
    var sourceCode = source.map(Languages.code) ?? "auto"
    let targetCode = Languages.code(target)
    var corrections = TranslationPreferences.corrections()
    if source == nil {
        let exact = corrections.filter {
            TranslationCorrection.matching(text, from: $0.from, to: targetCode, in: [$0]) != nil
        }
        if exact.count == 1, let preferred = exact.first {
            sourceCode = preferred.from
            corrections = [preferred]
        } else {
            corrections = []
        }
    }
    return try await CloudTranslation.translate(text, from: sourceCode, to: targetCode,
                                                endpoint: service, token: previewToken, corrections: corrections)
}
