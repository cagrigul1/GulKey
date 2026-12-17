import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import GulKeyCore

final class GeminiTranslationTests: XCTestCase {
    func testRoutesTurkishWithPersianAndBothKurdishVarietiesToGemini() {
        for (from, to) in [("tr", "fa"), ("fa", "tr"), ("tr", "kmr"), ("kmr", "tr"), ("tr", "ckb"), ("ckb", "tr")] {
            XCTAssertEqual(TranslationRoute.resolve(from: from, to: to, sameLanguage: false), .gemini)
        }
        for (from, to) in [("tr", "en"), ("en", "tr"), ("tr", "ru"), ("ru", "tr")] {
            XCTAssertEqual(TranslationRoute.resolve(from: from, to: to, sameLanguage: false), .apple)
        }
        XCTAssertEqual(TranslationRoute.resolve(from: "en", to: "fa", sameLanguage: false), .unsupported)
        XCTAssertEqual(TranslationRoute.resolve(from: "fa", to: "fa", sameLanguage: true), .unchanged)
        XCTAssertEqual(TranslationRoute.resolve(from: "ckb", to: "kmr", sameLanguage: false), .unsupported)
    }

    func testCloudDetectionCandidatesLeaveClearlyEnglishRussianAndTurkishOnDevice() {
        XCTAssertTrue(TranslationRoute.needsCloudLanguageDetection("سلام، حالت خوبه؟", recognizedCode: "fa"))
        XCTAssertTrue(TranslationRoute.needsCloudLanguageDetection("سڵاو، دەتوانیت سبەی بێیت؟", recognizedCode: "ar"))
        XCTAssertTrue(TranslationRoute.needsCloudLanguageDetection("Silav, tu dikarî sibê werî?", recognizedCode: "tr"))
        XCTAssertTrue(TranslationRoute.needsCloudLanguageDetection("ez bas im", recognizedCode: nil))
        XCTAssertFalse(TranslationRoute.needsCloudLanguageDetection("I will call tomorrow.", recognizedCode: "en"))
        XCTAssertFalse(TranslationRoute.needsCloudLanguageDetection("I will call سارا tomorrow.", recognizedCode: "en"))
        XCTAssertTrue(TranslationRoute.needsCloudLanguageDetection("Ji min re telefon bike.", recognizedCode: "tr"))
        XCTAssertFalse(TranslationRoute.needsCloudLanguageDetection("Позвоню завтра.", recognizedCode: "ru"))
        XCTAssertFalse(TranslationRoute.needsCloudLanguageDetection("Yarın seni ararım.", recognizedCode: "tr"))
        XCTAssertFalse(TranslationRoute.needsCloudLanguageDetection("https://example.com/123", recognizedCode: nil))
    }

    func testClipboardUsesOneStructuredRequestForDetectionAndTranslation() async throws {
        let result = try await GeminiTranslation.detectAndTranslateClipboard("سڵاو، دەتوانیت سبەی بێیت؟", key: "test-key") { request in
            let data = try XCTUnwrap(request.httpBody)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            let config = json["generationConfig"] as? [String: Any]
            XCTAssertEqual(config?["responseMimeType"] as? String, "application/json")
            return (
                try Self.clipboardResponse(language: "ckb", translation: "Selam, yarın gelebilir misin?"),
                try Self.response(for: request, status: 200)
            )
        }
        XCTAssertEqual(result, "Selam, yarın gelebilir misin?")
    }

    func testClipboardDoesNotAcceptUnsupportedLanguageOrIncompleteTranslation() async {
        for (language, result, expected) in [
            ("other", "Bunu gösterme", GeminiTranslationError.unrecognizedClipboard),
            ("kmr", "  ", GeminiTranslationError.invalidResponse)
        ] {
            do {
                _ = try await GeminiTranslation.detectAndTranslateClipboard("Pano", key: "test-key") { request in
                    (try Self.clipboardResponse(language: language, translation: result), try Self.response(for: request, status: 200))
                }
                XCTFail("Expected clipboard result to be rejected")
            } catch {
                XCTAssertEqual(error as? GeminiTranslationError, expected)
            }
        }
    }

    func testRequestUsesFlashLiteAndSeparatesSourceFromInstructions() async throws {
        let source = "یه کم دیر می‌رسم، منتظرم نمون."
        let expected = "Biraz geç kalacağım, beni bekleme."
        let result = try await GeminiTranslation.translate(source, from: "fa", to: "tr", key: "test-key") { request in
            XCTAssertEqual(request.url?.host, "generativelanguage.googleapis.com")
            XCTAssertEqual(request.url?.path, "/v1beta/models/gemini-3.5-flash-lite:generateContent")
            XCTAssertNil(request.url?.query)
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "x-goog-api-key"), "test-key")
            let data = try XCTUnwrap(request.httpBody)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            let instruction = (json["systemInstruction"] as? [String: [[String: String]]])?["parts"]?.first?["text"]
            let content = (json["contents"] as? [[String: [[String: String]]]])?.first?["parts"]?.first?["text"]
            XCTAssertTrue(instruction?.contains("Iranian Persian (Farsi) chat message into Turkish") == true)
            XCTAssertTrue(instruction?.contains("Ben dönene kadar ona bir şey söyleme.") == true)
            XCTAssertFalse(instruction?.contains("Kapıyı kilitleme") == true)
            XCTAssertFalse(instruction?.contains(source) == true)
            XCTAssertEqual(content, source)
            return (
                Data("""
                {"candidates":[{"content":{"parts":[{"text":"internal reasoning","thought":true},{"text":"\(expected)"}]},"finishReason":"STOP"}]}
                """.utf8),
                try Self.response(for: request, status: 200)
            )
        }
        XCTAssertEqual(result, expected)
    }

    func testRejectedCredentialsAndBusyResponsesThrow() async throws {
        let cases: [(Int, String, GeminiTranslationError)] = [
            (400, #"{"error":{"details":[{"reason":"API_KEY_INVALID"}]}}"#, .invalidKey),
            (403, "{}", .invalidKey),
            (429, "{}", .serviceBusy),
            (503, "{}", .serviceBusy)
        ]

        for (status, body, expected) in cases {
            await assertFailure(expected) { request in
                (Data(body.utf8), try Self.response(for: request, status: status))
            }
        }
    }

    func testEmptyBlockedAndTruncatedResponsesThrow() async throws {
        let bodies = [
            #"{"candidates":[{"content":{"parts":[{"text":"   "}]},"finishReason":"STOP"}]}"#,
            #"{"promptFeedback":{"blockReason":"SAFETY"}}"#,
            #"{"candidates":[{"content":{"parts":[{"text":"partial"}]},"finishReason":"MAX_TOKENS"}]}"#
        ]
        for body in bodies {
            await assertFailure(.invalidResponse) { request in
                (Data(body.utf8), try Self.response(for: request, status: 200))
            }
        }
    }

    func testTransportFailureAndCancellationAreSeparate() async throws {
        await assertFailure(.connectionFailed) { _ in throw URLError(.timedOut) }
        do {
            _ = try await GeminiTranslation.translate("Merhaba", from: "tr", to: "fa", key: "test-key") { _ in
                throw CancellationError()
            }
            XCTFail("Expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testMissingKeyAndUnsupportedPairNeverReachNetwork() async throws {
        let transport: GeminiTranslation.Transport = { _ in
            XCTFail("The request should not reach the transport")
            throw URLError(.badServerResponse)
        }

        do {
            _ = try await GeminiTranslation.translate("Merhaba", from: "tr", to: "fa", key: " ", transport: transport)
            XCTFail("Expected missing key")
        } catch {
            XCTAssertEqual(error as? GeminiTranslationError, .missingKey)
        }
        do {
            _ = try await GeminiTranslation.translate("Hello", from: "en", to: "fa", key: "test-key", transport: transport)
            XCTFail("Expected unsupported pair")
        } catch {
            XCTAssertEqual(error as? GeminiTranslationError, .unsupportedPair)
        }
    }

    private func assertFailure(_ expected: GeminiTranslationError, transport: GeminiTranslation.Transport) async {
        do {
            _ = try await GeminiTranslation.translate("Merhaba", from: "tr", to: "fa", key: "test-key", transport: transport)
            XCTFail("Expected \(expected)")
        } catch {
            XCTAssertEqual(error as? GeminiTranslationError, expected)
        }
    }

    private static func clipboardResponse(language: String, translation: String) throws -> Data {
        let decoded = try JSONSerialization.data(withJSONObject: ["language": language, "translation": translation])
        let content = try XCTUnwrap(String(data: decoded, encoding: .utf8))
        return try JSONSerialization.data(withJSONObject: [
            "candidates": [["finishReason": "STOP", "content": ["parts": [["text": content]]]]]
        ])
    }

    private static func response(for request: URLRequest, status: Int) throws -> HTTPURLResponse {
        let url = try XCTUnwrap(request.url)
        return try XCTUnwrap(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
    }
}
