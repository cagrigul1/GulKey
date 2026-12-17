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

    private func ownsDraft(at snapshot: DraftSnapshot) -> Bool {
        guard document == snapshot.document, snapshot.hasText,
              let before = snapshot.before else { return false }
        return !typedText.isEmpty && before == typedText
            && (snapshot.selection ?? "").isEmpty && (snapshot.after ?? "").isEmpty
    }
}
