import Foundation

struct DraftSnapshot: Equatable {
    let document: UUID
    let before: String?
    let selection: String?
    let after: String?
    let hasText: Bool
}

struct DraftReplacement {
    enum Mode: Equatable {
        case selection
        case typedDraft
    }

    struct Plan: Equatable {
        let text: String
        let mode: Mode
        private let snapshot: DraftSnapshot

        init(text: String, mode: Mode, snapshot: DraftSnapshot) {
            self.text = text
            self.mode = mode
            self.snapshot = snapshot
        }

        func canApply(to current: DraftSnapshot) -> Bool {
            snapshot == current
        }

        func replacement(from translation: String, at current: DraftSnapshot) -> String? {
            guard canApply(to: current),
                  !translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return translation
        }

        func undo(after replacement: String, at current: DraftSnapshot) -> Undo? {
            guard replacement != text, !replacement.isEmpty,
                  current.document == snapshot.document, current.hasText,
                  (current.selection ?? "").isEmpty,
                  (current.after ?? "") == (snapshot.after ?? ""),
                  let before = current.before else { return nil }

            let prefix: String
            switch mode {
            case .typedDraft:
                guard snapshot.before == text else { return nil }
                prefix = ""
            case .selection:
                prefix = snapshot.before ?? ""
            }

            // Require the complete replacement to be visible and to begin at a character boundary.
            guard before == prefix + replacement, String(before.dropLast(replacement.count)) == prefix else {
                return nil
            }
            return Undo(original: text, characterCount: replacement.count, mode: mode, snapshot: current)
        }
    }

    struct Undo: Equatable {
        let original: String
        let characterCount: Int
        let mode: Mode
        private let translatedSnapshot: DraftSnapshot

        fileprivate init(original: String, characterCount: Int, mode: Mode, snapshot: DraftSnapshot) {
            self.original = original
            self.characterCount = characterCount
            self.mode = mode
            translatedSnapshot = snapshot
        }

        func canApply(to snapshot: DraftSnapshot) -> Bool {
            translatedSnapshot == snapshot
        }
    }

    enum Decision: Equatable {
        case empty
        case selectText
        case translate(Plan)
    }

    private var document: UUID?
    private var typedText = ""

    mutating func recordInsertion(_ text: String, at snapshot: DraftSnapshot) {
        if ownsDraft(at: snapshot) {
            typedText += text
        } else if !snapshot.hasText && (snapshot.selection ?? "").isEmpty
                    && (snapshot.before ?? "").isEmpty && (snapshot.after ?? "").isEmpty {
            document = snapshot.document
            typedText = text
        } else {
            self = Self()
        }
    }

    mutating func recordDeletion(at snapshot: DraftSnapshot) {
        if ownsDraft(at: snapshot), !typedText.isEmpty {
            typedText.removeLast()
        } else {
            self = Self()
        }
    }

    func decision(at snapshot: DraftSnapshot) -> Decision {
        if let selection = snapshot.selection, !selection.isEmpty {
            return selection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? .empty
                : .translate(Plan(text: selection, mode: .selection, snapshot: snapshot))
        }

        guard ownsDraft(at: snapshot) else {
            return snapshot.hasText ? .selectText : .empty
        }
        guard !typedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .empty
        }
        return .translate(Plan(text: typedText, mode: .typedDraft, snapshot: snapshot))
    }

    mutating func recordTranslation(_ replacement: String, for plan: Plan) {
        if plan.mode == .typedDraft {
            typedText = replacement
        } else {
            self = Self()
        }
    }

    mutating func recordUndo(_ undo: Undo, in document: UUID) {
        self = Self()
        if undo.mode == .typedDraft {
            self.document = document
            typedText = undo.original
        }
    }

    private func ownsDraft(at snapshot: DraftSnapshot) -> Bool {
        guard document == snapshot.document, snapshot.hasText,
              let before = snapshot.before else { return false }
        return !typedText.isEmpty && before == typedText
            && (snapshot.selection ?? "").isEmpty && (snapshot.after ?? "").isEmpty
    }
}

/// Tracks pasteboard revisions without storing copied text.
struct ClipboardTranslations {
    static func firstText(in items: [String]?) -> String? {
        items?.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    struct Ticket: Equatable {
        let revision: Int
        let document: UUID

        func isCurrent(revision: Int, document: UUID, enabled: Bool) -> Bool {
            enabled && self.revision == revision && self.document == document
        }
    }

    private var observedRevision: Int?
    private var unreadableRevision: Int?
    private var readFailures = 0

    mutating func reset(to revision: Int) {
        observedRevision = revision
        unreadableRevision = nil
        readFailures = 0
    }

    mutating func resume(current: Int, checkpoint: Int?) -> Int {
        // The pasteboard's change count resets after a reboot.
        let baseline = checkpoint.flatMap { $0 <= current ? $0 : nil } ?? current
        reset(to: baseline)
        return baseline
    }

    mutating func next(revision: Int, document: UUID, enabled: Bool, foregroundBusy: Bool) -> Ticket? {
        guard enabled, !foregroundBusy, observedRevision != revision else { return nil }
        observedRevision = revision
        return Ticket(revision: revision, document: document)
    }

    mutating func retry(_ ticket: Ticket) {
        if observedRevision == ticket.revision { observedRevision = nil }
    }

    mutating func recordReadFailure(_ ticket: Ticket) -> Bool {
        if unreadableRevision != ticket.revision {
            unreadableRevision = ticket.revision
            readFailures = 0
        }
        readFailures += 1
        guard readFailures < 3 else { return false }
        retry(ticket)
        return true
    }
}


enum DeleteRepeatTarget: Equatable {
    case draft(UUID)
    case correction

    func canRepeat(in draft: DraftSnapshot, correction: String?) -> Bool {
        switch self {
        case .draft(let document):
            return correction == nil && document == draft.document
                && (draft.before?.isEmpty == false || draft.selection?.isEmpty == false)
        case .correction:
            return correction?.isEmpty == false
        }
    }
}
