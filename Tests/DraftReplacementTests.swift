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

    func testUndoRestoresTranslatedKeyboardDraftIncludingCombinedEmoji() throws {
        var draft = DraftReplacement()
        draft.recordInsertion("Merhaba", at: snapshot(hasText: false))
        guard case .translate(let plan) = draft.decision(at: snapshot(before: "Merhaba")) else {
            return XCTFail("Expected a tracked draft")
        }
        let translated = snapshot(before: "Hello 👩‍💻")
        let undo = try XCTUnwrap(plan.undo(after: "Hello 👩‍💻", at: translated))
        XCTAssertEqual(undo.characterCount, 7)
        XCTAssertEqual(undo.original, "Merhaba")
        XCTAssertTrue(undo.canApply(to: translated))
        draft.recordUndo(undo, in: document)
        guard case .translate(let restored) = draft.decision(at: snapshot(before: "Merhaba")) else {
            return XCTFail("The restored draft should still be owned by GulKey")
        }
        XCTAssertEqual(restored.text, "Merhaba")
    }

    func testSelectionUndoPreservesPrefixAndSuffix() throws {
        guard case .translate(let plan) = DraftReplacement().decision(
            at: snapshot(before: "Önce ", selection: "selam", after: " sonra.")
        ) else { return XCTFail("Expected selected text") }
        let replaced = snapshot(before: "Önce hello", after: " sonra.")
        let undo = try XCTUnwrap(plan.undo(after: "hello", at: replaced))
        XCTAssertTrue(undo.canApply(to: replaced))
        XCTAssertEqual(undo.original, "selam")
        XCTAssertEqual(undo.characterCount, 5)
        XCTAssertFalse(undo.canApply(to: snapshot(before: "Önce hello!", after: " sonra.")))
        XCTAssertFalse(undo.canApply(to: snapshot(before: "Önce ", after: "hello sonra.")))
        XCTAssertFalse(undo.canApply(to: snapshot(before: "Önce hello", after: " değişti.")))
        XCTAssertFalse(undo.canApply(to: DraftSnapshot(document: UUID(), before: "Önce hello",
                                                     selection: nil, after: " sonra.", hasText: true)))
    }

    func testUndoIsUnavailableIfContextIsTruncatedOrReplacementJoinsAPrefixCharacter() {
        guard case .translate(let plan) = DraftReplacement().decision(
            at: snapshot(before: "A", selection: "before", after: "Z")
        ) else { return XCTFail("Expected a selection") }
        XCTAssertNil(plan.undo(after: "hello", at: snapshot(before: "ello", after: "Z")))
        XCTAssertNil(plan.undo(after: "\u{0301}", at: snapshot(before: "A\u{0301}", after: "Z")))
    }

    func testUndoSupportsASelectionAtTheStartOfTheDocument() throws {
        guard case .translate(let plan) = DraftReplacement().decision(
            at: snapshot(selection: "selam")
        ) else { return XCTFail("Expected a selection") }
        let undo = try XCTUnwrap(plan.undo(after: "hello", at: snapshot(before: "hello")))
        XCTAssertEqual(undo.original, "selam")
        XCTAssertNil(plan.undo(after: "selam", at: snapshot(before: "selam")))
    }

    func testClipboardProcessesEachNewRevisionOnlyOnceAndWaitsForTheDraft() {
        var gate = ClipboardTranslations()
        gate.reset(to: 5)
        XCTAssertNil(gate.next(revision: 5, document: document, enabled: true, foregroundBusy: false))
        XCTAssertNil(gate.next(revision: 6, document: document, enabled: false, foregroundBusy: false))
        XCTAssertNil(gate.next(revision: 6, document: document, enabled: true, foregroundBusy: true))
        XCTAssertNotNil(gate.next(revision: 6, document: document, enabled: true, foregroundBusy: false))
        XCTAssertNil(gate.next(revision: 6, document: document, enabled: true, foregroundBusy: false))
    }

    func testClipboardResumesAfterAnAppHidesAndRecreatesTheKeyboard() {
        var reopened = ClipboardTranslations()
        XCTAssertEqual(reopened.resume(current: 13, checkpoint: 12), 12)
        XCTAssertEqual(reopened.next(revision: 13, document: document,
                                     enabled: true, foregroundBusy: false)?.revision, 13)
        XCTAssertNil(reopened.next(revision: 13, document: document, enabled: true, foregroundBusy: false))
    }

    func testClipboardDoesNotReadExistingContentOnFirstEnableOrAfterCounterReset() {
        for checkpoint in [nil, 14] as [Int?] {
            var reopened = ClipboardTranslations()
            XCTAssertEqual(reopened.resume(current: 3, checkpoint: checkpoint), 3)
            XCTAssertNil(reopened.next(revision: 3, document: document, enabled: true, foregroundBusy: false))
        }
    }

    func testClipboardFindsTextAfterBlankItemsWithoutAlteringIt() {
        XCTAssertEqual(ClipboardTranslations.firstText(in: ["", " \n", " Hello! ", "Later"]), " Hello! ")
        XCTAssertNil(ClipboardTranslations.firstText(in: [" ", "\n"]))
        XCTAssertNil(ClipboardTranslations.firstText(in: nil))
    }

    func testTemporarilyUnreadableClipboardRevisionCanBeRetried() throws {
        var gate = ClipboardTranslations()
        gate.reset(to: 4)
        for expectedRetry in [true, true, false] {
            let ticket = try XCTUnwrap(gate.next(revision: 5, document: document,
                                                 enabled: true, foregroundBusy: false))
            XCTAssertEqual(gate.recordReadFailure(ticket), expectedRetry)
        }
        XCTAssertNil(gate.next(revision: 5, document: document, enabled: true, foregroundBusy: false))
        let newTicket = try XCTUnwrap(gate.next(revision: 6, document: document,
                                                enabled: true, foregroundBusy: false))
        XCTAssertTrue(gate.recordReadFailure(newTicket))
    }

    func testExpiredClipboardTicketCannotRequeueANewerRevision() throws {
        var gate = ClipboardTranslations()
        let original = try XCTUnwrap(gate.next(revision: 5, document: document,
                                               enabled: true, foregroundBusy: false))
        XCTAssertNotNil(gate.next(revision: 6, document: document, enabled: true, foregroundBusy: false))
        gate.retry(original)
        XCTAssertNil(gate.next(revision: 6, document: document, enabled: true, foregroundBusy: false))
    }

    func testOnlyLatestClipboardResultInTheSameEnabledDocumentCanBeShown() throws {
        var gate = ClipboardTranslations()
        let early = try XCTUnwrap(gate.next(revision: 10, document: document, enabled: true, foregroundBusy: false))
        let latest = try XCTUnwrap(gate.next(revision: 11, document: document, enabled: true, foregroundBusy: false))
        XCTAssertFalse(early.isCurrent(revision: 11, document: document, enabled: true))
        XCTAssertFalse(latest.isCurrent(revision: 11, document: UUID(), enabled: true))
        XCTAssertFalse(latest.isCurrent(revision: 11, document: document, enabled: false))
        XCTAssertTrue(latest.isCurrent(revision: 11, document: document, enabled: true))
    }

    func testDeleteRepeatStopsAtTheStartAndCannotDeleteInAnotherDocument() {
        let target = DeleteRepeatTarget.draft(document)
        XCTAssertTrue(target.canRepeat(in: snapshot(before: "merhaba"), correction: nil))
        XCTAssertTrue(target.canRepeat(in: snapshot(selection: "selam"), correction: nil))
        XCTAssertFalse(target.canRepeat(in: snapshot(before: "", after: "merhaba"), correction: nil))
        XCTAssertFalse(target.canRepeat(in: snapshot(before: "merhaba"), correction: "düzeltme"))
        let other = DraftSnapshot(document: UUID(), before: "mesaj", selection: nil, after: nil, hasText: true)
        XCTAssertFalse(target.canRepeat(in: other, correction: nil))
    }

    func testDeleteRepeatInCorrectionDoesNotFallThroughToTheChatDraft() {
        let target = DeleteRepeatTarget.correction
        XCTAssertTrue(target.canRepeat(in: snapshot(), correction: "ç"))
        XCTAssertFalse(target.canRepeat(in: snapshot(before: "sohbet"), correction: ""))
        XCTAssertFalse(target.canRepeat(in: snapshot(before: "sohbet"), correction: nil))
    }

    private func snapshot(before: String? = nil, selection: String? = nil, after: String? = nil, hasText: Bool = true) -> DraftSnapshot {
        DraftSnapshot(document: document, before: before, selection: selection, after: after, hasText: hasText)
    }
}
