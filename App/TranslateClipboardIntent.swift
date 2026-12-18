import AppIntents
import Foundation

enum ShortcutTranslationLanguage: String, AppEnum {
    case tr, en, ru, fa, kmr, ckb

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Hedef dil"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .tr: "Türkçe",
        .en: "İngilizce",
        .ru: "Rusça",
        .fa: "Farsça",
        .kmr: "Kurmancî",
        .ckb: "Soranî",
    ]
}

struct TranslateClipboardIntent: AppIntent {
    static let title: LocalizedStringResource = "GulKey ile Çevir"
    static let description = IntentDescription(
        "Verilen metnin dilini algılar ve seçilen dile çevirmek için GulKey’in çevrimiçi servisini kullanır."
    )
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Metin", description: "Panoyu Al eyleminden gelen kopyalanmış metin.")
    var text: String

    @Parameter(title: "Hedef dil", default: .tr)
    var target: ShortcutTranslationLanguage

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$text) metnini \(\.$target) diline çevir")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ShortcutTranslationFailure.emptyText
        }
        let result = try await translateMessage(
            text, from: nil, to: Locale.Language(identifier: target.rawValue), allowsCloudAccess: true
        )
        return .result(value: result.translation)
    }
}

private enum ShortcutTranslationFailure: LocalizedError {
    case emptyText

    var errorDescription: String? { "Panoda çevrilecek metin yok." }
}
