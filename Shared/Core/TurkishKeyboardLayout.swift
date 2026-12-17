import Foundation

struct TurkishKeyboardLayout: Equatable {
    static let horizontalInset: Double = 6
    static let verticalInset: Double = 5
    static let sectionSpacing: Double = 5

    let narrow: Bool
    let compactHeight: Bool

    init(width: Double, compactHeight: Bool) {
        narrow = width < 540
        self.compactHeight = compactHeight
    }

    var letterRows: [String] { ["qwertyuıopğü", "asdfghjklşi", "zxcvbnmöç"] }
    var secondRowInset: Double { narrow ? 9 : 18 }
    var rowHeight: Double { compactHeight ? 37 : (narrow ? 50 : 52) }
    var toolbarHeight: Double { compactHeight ? 35 : 42 }
    var previewHeight: Double { compactHeight ? 36 : 44 }
    var letterSize: Double { compactHeight ? 20 : (narrow ? 22 : 25) }
    var specialKeyWidth: Double { narrow ? 48 : 58 }

    func height(rowCount: Int, showsPreview: Bool) -> Double {
        2 * Self.verticalInset + Self.sectionSpacing + toolbarHeight + rowHeight * Double(rowCount)
            + (showsPreview ? previewHeight + Self.sectionSpacing : 0)
    }
}
