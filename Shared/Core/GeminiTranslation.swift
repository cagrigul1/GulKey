import Dispatch
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct TranslationCorrection: Codable, Equatable, Sendable {
    let from: String
    let to: String
    let source: String
    let translation: String

    private var identity: String {
        [from, to, Self.normalize(source)].joined(separator: "\u{1F}")
    }

    static func record(_ value: Self, in previous: [Self]) -> [Self] {
        [value] + previous.filter { $0.identity != value.identity }.prefix(39)
    }

    static func matching(_ text: String, from: String, to: String, in values: [Self]) -> Self? {
        values.first { $0.from == from && $0.to == to && normalize($0.source) == normalize(text) }
    }

    static func examples(for text: String, from: String, to: String, in values: [Self]) -> [Self] {
        let words = Set(normalize(text).split { !$0.isLetter && !$0.isNumber })
        return Array(values.filter {
            let correctedWords = Set(normalize($0.source).split { !$0.isLetter && !$0.isNumber })
            return $0.from == from && $0.to == to && $0.source.utf16.count <= 300 &&
                $0.translation.utf16.count <= 300 && correctedWords.intersection(words).count >= 2
        }.prefix(3))
    }

    private static func normalize(_ value: String) -> String {
        value.precomposedStringWithCanonicalMapping.split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}

struct CloudTranslation {
    struct Result: Codable, Equatable, Sendable {
        let translation: String
        let sourceLanguage: String
    }

    private struct Request: Encodable {
        struct Example: Encodable {
            let source: String
            let translation: String
        }

        let text: String
        let from: String
        let to: String
        let preferences: [Example]
        let approvedTranslation: String?
        let detectAnySource: Bool?
    }

    enum Failure: LocalizedError, Equatable {
        case fullAccess, unavailable, connection, invalidText, unknownLanguage, busy, unsupportedPair

        var errorDescription: String? {
            switch self {
            case .fullAccess: return "Çeviri için klavye ayarlarında Tam Erişime İzin Ver’i aç."
            case .unavailable: return "Çeviri şu anda kullanılamıyor. Biraz sonra tekrar dene."
            case .connection: return "Çeviri servisine ulaşılamadı. İnternet bağlantını kontrol et."
            case .invalidText: return "Çevrilecek metin 2.400 karakteri geçmemeli."
            case .unknownLanguage: return "Metnin dili algılanamadı. Kaynak dili seçip tekrar dene."
            case .busy: return "Çeviri servisi yoğun. Biraz sonra tekrar dene."
            case .unsupportedPair: return "Bu dil çifti desteklenmiyor."
            }
        }
    }

    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 16
        config.httpShouldSetCookies = false
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    static func translate(
        _ text: String, from: String, to: String, endpoint: URL, token: String,
        corrections: [TranslationCorrection] = [],
        transport: Transport = { try await session.data(for: $0) }
    ) async throws -> Result {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.utf16.count <= 2400 else {
            throw Failure.invalidText
        }
        let route = TranslationRoute.resolve(from: from, to: to)
        guard route != .unsupported else { throw Failure.unsupportedPair }
        if route == .unchanged { return Result(translation: text, sourceLanguage: from) }
        let approved = TranslationCorrection.matching(text, from: from, to: to, in: corrections)

        guard endpoint.scheme == "https", !token.isEmpty else { throw Failure.unavailable }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let examples = TranslationCorrection.examples(for: text, from: from, to: to, in: corrections)
        request.httpBody = try JSONEncoder().encode(Request(
            text: text, from: from, to: to,
            preferences: approved == nil ? examples.map { .init(source: $0.source, translation: $0.translation) } : [],
            approvedTranslation: approved?.translation,
            detectAnySource: from == "auto" ? true : nil
        ))
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            throw Failure.connection
        }
        guard let http = response as? HTTPURLResponse else { throw Failure.unavailable }
        switch http.statusCode {
        case 200: break
        case 422: throw Failure.unknownLanguage
        case 429: throw Failure.busy
        default: throw Failure.unavailable
        }
        guard let result = try? JSONDecoder().decode(Result.self, from: data),
              from == "auto" ? isDetectedLanguageCode(result.sourceLanguage) : result.sourceLanguage == from,
              !result.translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw Failure.unavailable
        }
        return result
    }

    private static func isDetectedLanguageCode(_ code: String) -> Bool {
        (2...3).contains(code.utf8.count) && code.utf8.allSatisfy { (97...122).contains($0) }
    }
}

/// Device-local latency samples contain no request or response text.
struct TranslationTiming: Codable, Equatable, Sendable {
    enum Channel: String, Codable, Sendable {
        case keyboard, clipboard, automaticClipboard, application
    }

    enum Outcome: String, Codable, Sendable {
        case succeeded, failed, cancelled
    }

    let channel: Channel
    let outcome: Outcome
    let milliseconds: Int

    static var now: UInt64 { DispatchTime.now().uptimeNanoseconds }

    init(channel: Channel, outcome: Outcome, startedAt: UInt64, endedAt: UInt64 = Self.now) {
        self.channel = channel
        self.outcome = outcome
        let duration = endedAt >= startedAt ? endedAt - startedAt : 0
        self.milliseconds = Int(min(duration / 1_000_000, 60_000))
    }

    static func recording(_ sample: Self, in history: [Self]) -> [Self] {
        Array(([sample] + history).prefix(30))
    }

    static func averageSuccessful(in history: [Self]) -> Int? {
        let completed = history.filter { $0.outcome == .succeeded }
        guard !completed.isEmpty else { return nil }
        return completed.map(\.milliseconds).reduce(0, +) / completed.count
    }
}
