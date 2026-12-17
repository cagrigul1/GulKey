import Foundation
import XCTest
@testable import GulKeyCore

final class TurkishKeyboardLayoutTests: XCTestCase {
    func testAllTurkishQCharactersStayInTheirThreeRows() {
        let layout = TurkishKeyboardLayout(width: 390, compactHeight: false)
        XCTAssertEqual(layout.letterRows, ["qwertyuıopğü", "asdfghjklşi", "zxcvbnmöç"])
        XCTAssertEqual(layout.letterRows.joined().count, 32)
        XCTAssertEqual(Set(layout.letterRows.joined()), Set("abcçdefgğhıijklmnoöprsştuüvyzqwx"))
        XCTAssertGreaterThanOrEqual(layout.rowHeight, 44)
    }

    func testGeometryAdaptsWithoutMovingCharactersAcrossRows() {
        let wide = TurkishKeyboardLayout(width: 760, compactHeight: false)
        let floating = TurkishKeyboardLayout(width: 320, compactHeight: false)
        let landscape = TurkishKeyboardLayout(width: 740, compactHeight: true)
        XCTAssertEqual(wide.letterRows, floating.letterRows)
        XCTAssertLessThan(floating.secondRowInset, wide.secondRowInset)
        XCTAssertLessThan(landscape.rowHeight, wide.rowHeight)
    }

    func testPreviewGetsItsOwnRoomWithoutReducingAnyKeyRow() {
        let layout = TurkishKeyboardLayout(width: 390, compactHeight: false)
        let rows = layout.letterRows.count + 1
        let writing = layout.height(rowCount: rows, showsPreview: false)
        let previewing = layout.height(rowCount: rows, showsPreview: true)
        XCTAssertEqual(previewing - writing, layout.previewHeight + TurkishKeyboardLayout.sectionSpacing)
    }
}
