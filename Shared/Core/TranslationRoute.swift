enum TranslationRoute: Equatable, Sendable {
    case unchanged
    case apple
    case gemini
    case unsupported

    static let cloudLanguageCodes: Set<String> = ["fa", "kmr", "ckb"]

    static func resolve(from source: String, to target: String, sameLanguage: Bool) -> Self {
        if sameLanguage { return .unchanged }
        if cloudLanguageCodes.contains(source) || cloudLanguageCodes.contains(target) {
            return source == "tr" || target == "tr" ? .gemini : .unsupported
        }
        return .apple
    }

    static func needsCloudLanguageDetection(_ text: String, recognizedCode: String?) -> Bool {
        if let recognizedCode, cloudLanguageCodes.contains(recognizedCode) || recognizedCode == "ku" {
            return true
        }
        let letters = text.unicodeScalars.filter { $0.properties.isAlphabetic }
        let arabicLetters = letters.filter { (0x0600...0x06FF).contains($0.value) }.count
        if arabicLetters > 0 && arabicLetters * 2 >= letters.count { return true }

        let words = text.lowercased().split { !$0.isLetter }.map(String.init)
        let kurmanjiWords: Set<String> = [
            "silav", "spas", "çawa", "başî", "bibore", "dikarî", "dikarim",
            "dixwazim", "dixwazî", "nizanim", "dizanim", "dibêjim", "dibînim",
            "hewce", "nabe", "şevbaş", "rojbaş", "hevdu", "hevalê", "hevalên",
            "destê", "dayikê", "xweş", "şûnda", "lihev"
        ]
        if words.contains(where: kurmanjiWords.contains) { return true }

        let kurmanjiFunctionWords: Set<String> = ["ez", "hûn", "ew", "em", "min", "tu", "ji", "li", "re", "di", "bi"]
        if Set(words).intersection(kurmanjiFunctionWords).count >= 3 { return true }

        let kurmanjiPhrases = ["ji te", "ji kerema", "ez ê", "em ê", "hûn ê", "li ku", "ê were", "ez jî", "tu cawa", "ez baş im", "ez bas im"]
        let normalized = " " + words.joined(separator: " ") + " "
        return kurmanjiPhrases.contains { normalized.contains(" \($0) ") }
    }
}
