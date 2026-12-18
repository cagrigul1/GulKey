import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import GulKeyCore

final class CloudTranslationTests: XCTestCase {
    func testTimingEncodesOnlyOperationDurationAndOutcome() throws {
        let sample = TranslationTiming(channel: .automaticClipboard, outcome: .succeeded, startedAt: 0, endedAt: 1_450_000_000)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(sample)) as? [String: Any])
        XCTAssertEqual(Set(json.keys), ["channel", "outcome", "milliseconds"])
        XCTAssertEqual(json["channel"] as? String, "automaticClipboard")
        XCTAssertEqual(json["outcome"] as? String, "succeeded")
        XCTAssertEqual(json["milliseconds"] as? Int, 1450)
    }

    func testTimingHistoryIsBoundedAndAverageExcludesFailedAndCancelledRequests() {
        let success = TranslationTiming(channel: .keyboard, outcome: .succeeded, startedAt: 0, endedAt: 450_000_000)
        let second = TranslationTiming(channel: .clipboard, outcome: .succeeded, startedAt: 0, endedAt: 550_000_000)
        let failed = TranslationTiming(channel: .application, outcome: .failed, startedAt: 0, endedAt: 10_000_000_000)
        let cancelled = TranslationTiming(channel: .keyboard, outcome: .cancelled, startedAt: 0, endedAt: 20_000_000)
        XCTAssertEqual(TranslationTiming.averageSuccessful(in: [success, failed, second, cancelled]), 500)
        XCTAssertNil(TranslationTiming.averageSuccessful(in: [failed, cancelled]))
        let history = TranslationTiming.recording(success, in: Array(repeating: failed, count: 40))
        XCTAssertEqual(history.count, 30)
        XCTAssertEqual(history.first, success)
    }

    func testAllRequestedDirectionsUseTheCloud() {
        for code in ["en", "ru", "fa", "kmr", "ckb"] {
            XCTAssertEqual(TranslationRoute.resolve(from: "tr", to: code), .cloud)
            XCTAssertEqual(TranslationRoute.resolve(from: code, to: "tr"), .cloud)
        }
        XCTAssertEqual(TranslationRoute.resolve(from: "auto", to: "tr"), .cloud)
        XCTAssertEqual(TranslationRoute.resolve(from: "tr", to: "tr"), .unchanged)
        XCTAssertEqual(TranslationRoute.resolve(from: "garbage", to: "tr"), .unsupported)
    }

    func testCorrectionSendsTheLatestApprovedValueToTheService() async throws {
        let previous = TranslationCorrection(from: "tr", to: "en", source: "nasılsın", translation: "How are you?")
        let revised = TranslationCorrection(from: "tr", to: "en", source: " nasılsın ", translation: "How’s it going?")
        let saved = TranslationCorrection.record(revised, in: [previous])
        XCTAssertEqual(saved, [revised])
        let translated = try await CloudTranslation.translate(
            "nasılsın", from: "tr", to: "en", endpoint: URL(string: "https://example.test/translate")!,
            token: "preview", corrections: saved
        ) { request in
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any])
            XCTAssertEqual(body["approvedTranslation"] as? String, revised.translation)
            let url = try XCTUnwrap(request.url)
            let bytes = try JSONEncoder().encode(CloudTranslation.Result(translation: revised.translation, sourceLanguage: "tr"))
            return (bytes, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        XCTAssertEqual(translated.translation, revised.translation)
    }

    func testSimilarCorrectionIsSentWithTheSameDirection() async throws {
        let prior = TranslationCorrection(from: "tr", to: "en", source: "Müsait olunca yaz.", translation: "Text me when free.")
        let reversed = TranslationCorrection(from: "en", to: "tr", source: "Müsait olunca", translation: "Different direction")
        let endpoint = URL(string: "https://example.test/translate")!
        let translated = try await CloudTranslation.translate(
            "Müsait olunca beni ara.", from: "tr", to: "en", endpoint: endpoint,
            token: "preview", corrections: [prior, reversed]
        ) { request in
            XCTAssertEqual(request.url, endpoint)
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer preview")
            XCTAssertNil(request.value(forHTTPHeaderField: "x-goog-api-key"))
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any])
            let examples = try XCTUnwrap(body["preferences"] as? [[String: String]])
            XCTAssertEqual(examples.count, 1)
            XCTAssertEqual(examples.first?["translation"], prior.translation)
            let bytes = Data(#"{"translation":"Call me when you’re free.","sourceLanguage":"tr"}"#.utf8)
            return (bytes, HTTPURLResponse(url: endpoint, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        XCTAssertEqual(translated.translation, "Call me when you’re free.")
    }

    func testClipboardCanDetectJapaneseAndTranslateIntoPersian() async throws {
        let endpoint = URL(string: "https://example.test/translate")!
        let result = try await CloudTranslation.translate(
            "明日会える？", from: "auto", to: "fa", endpoint: endpoint, token: "preview"
        ) { request in
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any])
            XCTAssertEqual(body["detectAnySource"] as? Bool, true)
            XCTAssertEqual(body["to"] as? String, "fa")
            let bytes = Data(#"{"translation":"فردا می‌بینمت؟","sourceLanguage":"ja"}"#.utf8)
            return (bytes, HTTPURLResponse(url: endpoint, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        XCTAssertEqual(result.sourceLanguage, "ja")
    }

    func testUnknownClipboardSourceFailsWithoutReturningAReplacement() async {
        let endpoint = URL(string: "https://example.test/translate")!
        do {
            _ = try await CloudTranslation.translate("x", from: "auto", to: "tr", endpoint: endpoint, token: "preview") { _ in
                (Data(), HTTPURLResponse(url: endpoint, statusCode: 422, httpVersion: nil, headerFields: nil)!)
            }
            XCTFail("Unknown clipboard text should not produce a replacement")
        } catch {
            XCTAssertEqual(error as? CloudTranslation.Failure, .unknownLanguage)
        }
    }
}
