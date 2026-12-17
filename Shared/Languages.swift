import Foundation
import Translation

enum Languages {
    static let turkish = Locale.Language(identifier: "tr")
    static let english = Locale.Language(identifier: "en")
    static let persian = Locale.Language(identifier: "fa")
    static let kurmanji = Locale.Language(identifier: "kmr-Latn")
    static let sorani = Locale.Language(identifier: "ckb-Arab")
    static let cloudChoices = [persian, kurmanji, sorani]
    static let defaultChoices = [turkish, english, Locale.Language(identifier: "ru")] + cloudChoices

    static func identifier(_ language: Locale.Language) -> String {
        language.maximalIdentifier
    }

    static func name(_ language: Locale.Language) -> String {
        if language.languageCode?.identifier == "kmr" { return "Kurmancî (Kürtçe)" }
        if language.languageCode?.identifier == "ckb" { return "Soranî (Kürtçe)" }
        let locale = Locale(identifier: "tr")
        return locale.localizedString(forIdentifier: identifier(language))
            ?? locale.localizedString(forLanguageCode: language.languageCode?.identifier ?? "")
            ?? identifier(language)
    }

    static func appleAvailability() -> LanguageAvailability {
        if #available(iOS 26.4, *) {
            return LanguageAvailability(preferredStrategy: .highFidelity)
        }
        return LanguageAvailability()
    }

    static func supported() async -> [Locale.Language] {
        let appleLanguages = await appleAvailability().supportedLanguages
        var available = appleLanguages.isEmpty ? defaultChoices : appleLanguages
        for language in cloudChoices where !available.contains(where: { matches($0, language) }) {
            available.append(language)
        }
        return available.sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
    }

    static func route(from source: Locale.Language, to target: Locale.Language) -> TranslationRoute {
        TranslationRoute.resolve(
            from: source.languageCode?.identifier ?? "",
            to: target.languageCode?.identifier ?? "",
            sameLanguage: matches(source, target)
        )
    }

    static func requiresCloudDetection(_ text: String, recognizedCode: String?, target: Locale.Language) -> Bool {
        matches(target, turkish)
            && TranslationRoute.needsCloudLanguageDetection(text, recognizedCode: recognizedCode)
    }

    static func matches(_ lhs: Locale.Language, _ rhs: Locale.Language) -> Bool {
        identifier(lhs) == identifier(rhs)
    }
}

enum KeyboardTranslationError: LocalizedError {
    case unavailable
    case downloadRequired

    var errorDescription: String? {
        switch self {
        case .unavailable: return "Bu dil çifti cihazında desteklenmiyor."
        case .downloadRequired: return "Bu dilleri GulKey uygulamasından indir."
        }
    }
}

@MainActor
func translateOnDevice(_ text: String, from source: Locale.Language, to target: Locale.Language) async throws -> String {
    if Languages.matches(source, target) { return text }

    let availability = Languages.appleAvailability()
    switch await availability.status(from: source, to: target) {
    case .installed:
        let session: TranslationSession
        if #available(iOS 26.4, *) {
            session = TranslationSession(installedSource: source, target: target, preferredStrategy: .highFidelity)
        } else {
            session = TranslationSession(installedSource: source, target: target)
        }
        return try await session.translate(text).targetText
    case .supported:
        throw KeyboardTranslationError.downloadRequired
    case .unsupported:
        throw KeyboardTranslationError.unavailable
    @unknown default:
        throw KeyboardTranslationError.unavailable
    }
}

@MainActor
func translateMessage(
    _ text: String,
    from source: Locale.Language,
    to target: Locale.Language,
    allowsCloudAccess: Bool
) async throws -> String {
    switch Languages.route(from: source, to: target) {
    case .unchanged:
        return text
    case .apple:
        return try await translateOnDevice(text, from: source, to: target)
    case .unsupported:
        throw GeminiTranslationError.unsupportedPair
    case .gemini:
        let key = try geminiTranslationKey(allowsCloudAccess: allowsCloudAccess)
        return try await GeminiTranslation.translate(
            text,
            from: source.languageCode?.identifier ?? "",
            to: target.languageCode?.identifier ?? "",
            key: key
        )
    }
}

@MainActor
func geminiTranslationKey(allowsCloudAccess: Bool) throws -> String {
    guard allowsCloudAccess else { throw GeminiTranslationError.fullAccessRequired }
    guard let key = try GeminiKeychain.read() else { throw GeminiTranslationError.missingKey }
    return key
}
