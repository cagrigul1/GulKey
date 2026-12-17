import Foundation
import XCTest
@testable import GulKeyCore

final class DraftReplacementTests: XCTestCase {
    private let document = UUID()

    func testKeyboardDraftIsReplacedAndCanBeTranslatedAgain() throws {
        var draft = DraftReplacement()
        draft.recordInsertion("Merhaba", at: snapshot(hasText: false))
        draft.recordInsertion(" dünya", at: snapshot(before: "Merhaba"))
        let original = snapshot(before: "Merhaba dünya")
        guard case .translate(let plan) = draft.decision(at: original) else {
            return XCTFail("Expected a complete draft")
        }
        XCTAssertEqual(plan.mode, .typedDraft)
        XCTAssertEqual(plan.text, "Merhaba dünya")
        XCTAssertTrue(plan.canApply(to: original))
        draft.recordTranslation("Hello world", for: plan)
        guard case .translate(let translated) = draft.decision(at: snapshot(before: "Hello world")) else {
            return XCTFail("Expected the translated draft to stay editable")
        }
        XCTAssertEqual(translated.text, "Hello world")
    }

    func testExistingOrTruncatedDraftNeedsSelection() {
        var draft = DraftReplacement()
        XCTAssertEqual(draft.decision(at: snapshot(before: "Existing")), .selectText)
        XCTAssertEqual(draft.decision(at: snapshot()), .selectText)
        draft.recordInsertion("A full paragraph", at: snapshot(hasText: false))
        XCTAssertEqual(draft.decision(at: snapshot(before: "paragraph")), .selectText)
        XCTAssertEqual(draft.decision(at: snapshot(before: "A full paragraph", after: "Suffix")), .selectText)
    }

    func testBlankResultOrDifferentDraftCannotClearTheInput() {
        var draft = DraftReplacement()
        draft.recordInsertion("Merhaba", at: snapshot(hasText: false))
        let original = snapshot(before: "Merhaba")
        guard case .translate(let plan) = draft.decision(at: original) else {
            return XCTFail("Expected a complete draft")
        }

        XCTAssertNil(plan.replacement(from: "  \n", at: original))
        XCTAssertNil(plan.replacement(from: "سلام", at: snapshot(before: "Merhaba!")))
        XCTAssertEqual(plan.replacement(from: "سلام", at: original), "سلام")
    }

    func testSelectedTextWithUnavailableContextCanBeTranslated() {
        let draft = DraftReplacement()
        let selected = snapshot(selection: "Translate me")
        guard case .translate(let plan) = draft.decision(at: selected) else {
            return XCTFail("Expected a selection")
        }
        XCTAssertEqual(plan.text, "Translate me")
        XCTAssertEqual(plan.mode, .selection)
        XCTAssertTrue(plan.canApply(to: selected))
        XCTAssertFalse(plan.canApply(to: snapshot(selection: "Translate me too")))
    }

    func testStaleDraftCannotOverwriteAnotherDocumentOrCaretPosition() {
        var draft = DraftReplacement()
        draft.recordInsertion("abc", at: snapshot(hasText: false))
        let original = snapshot(before: "abc")
        guard case .translate(let plan) = draft.decision(at: original) else {
            return XCTFail("Expected a draft")
        }
        XCTAssertFalse(plan.canApply(to: snapshot(before: "abcd")))
        XCTAssertFalse(plan.canApply(to: snapshot(before: "ab", after: "c")))
        XCTAssertFalse(plan.canApply(to: DraftSnapshot(document: UUID(), before: "abc", selection: nil, after: nil, hasText: true)))
    }

    func testDeletingCombinedEmojiTracksOneVisibleCharacter() {
        var draft = DraftReplacement()
        draft.recordInsertion("a👩‍💻", at: snapshot(hasText: false))
        draft.recordDeletion(at: snapshot(before: "a👩‍💻"))
        guard case .translate(let plan) = draft.decision(at: snapshot(before: "a")) else {
            return XCTFail("Expected remaining text")
        }
        XCTAssertEqual(plan.text, "a")
    }

    func testEmptyAndWhitespaceOnlyTextDoNotTranslate() {
        var draft = DraftReplacement()
        XCTAssertEqual(draft.decision(at: snapshot(hasText: false)), .empty)
        XCTAssertEqual(draft.decision(at: snapshot(selection: " \n")), .empty)
        draft.recordInsertion(" \n", at: snapshot(hasText: false))
        XCTAssertEqual(draft.decision(at: snapshot(before: " \n")), .empty)
    }

    private func snapshot(before: String? = nil, selection: String? = nil, after: String? = nil, hasText: Bool = true) -> DraftSnapshot {
        DraftSnapshot(document: document, before: before, selection: selection, after: after, hasText: hasText)
    }
}
