import Foundation

struct TurkishKeyboardLayout: Equatable {
    static let horizontalInset: Double = 3
    static let verticalInset: Double = 4
    static let sectionSpacing: Double = 4

    let usesTurkishRow: Bool
    let compactHeight: Bool

    init(width: Double, compactHeight: Bool) {
        // A twelve-key row needs this width to keep each touch target comfortably wide.
        usesTurkishRow = width < 540
        self.compactHeight = compactHeight
    }

    var letterRows: [String] {
        if usesTurkishRow {
            return ["qwertyuıop", "asdfghjkl", "zxcvbnm", "çğiöşü"]
        }
        return ["qwertyuıopğü", "asdfghjklşi", "zxcvbnmöç"]
    }

    var rowHeight: Double { compactHeight ? 38 : (usesTurkishRow ? 48 : 50) }
    var toolbarHeight: Double { compactHeight ? 36 : 44 }
    var previewHeight: Double { compactHeight ? 36 : 44 }
    var letterSize: Double { compactHeight ? 21 : 25 }
    var specialKeyWidth: Double { compactHeight ? 48 : 54 }

    func height(rowCount: Int, showsPreview: Bool) -> Double {
        2 * Self.verticalInset + Self.sectionSpacing + toolbarHeight + rowHeight * Double(rowCount)
            + (showsPreview ? previewHeight + Self.sectionSpacing : 0)
    }
}
