import Foundation
import XCTest
@testable import GulKeyCore

final class TurkishKeyboardLayoutTests: XCTestCase {
    func testNarrowWidthKeepsEveryTurkishQKeyReachableWithoutLongPress() {
        let layout = TurkishKeyboardLayout(width: 390, compactHeight: false)
        XCTAssertEqual(layout.letterRows.first, "qwertyuıop")
        XCTAssertEqual(layout.letterRows.last, "çğiöşü")
        XCTAssertEqual(layout.letterRows.map(\.count).max(), 10)
        XCTAssertEqual(layout.letterRows.joined().count, 32)
        XCTAssertEqual(Set(layout.letterRows.joined()), Set("abcçdefgğhıijklmnoöprsştuüvyzqwx"))
        let keyWidth = (390 - 2 * TurkishKeyboardLayout.horizontalInset) / 10
        XCTAssertEqual(keyWidth, 38.4, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(layout.rowHeight, 44)
    }

    func testWideAndFloatingLayoutsUseTheActualKeyboardWidth() {
        let wide = TurkishKeyboardLayout(width: 760, compactHeight: false)
        let floating = TurkishKeyboardLayout(width: 320, compactHeight: false)
        let landscape = TurkishKeyboardLayout(width: 740, compactHeight: true)
        XCTAssertEqual(wide.letterRows.count, 3)
        XCTAssertEqual(floating.letterRows.count, 4)
        XCTAssertEqual(landscape.letterRows.count, 3)
        XCTAssertLessThan(landscape.rowHeight, wide.rowHeight)
        XCTAssertEqual(Set(wide.letterRows.joined()), Set(floating.letterRows.joined()))
    }

    func testPreviewGetsItsOwnRoomWithoutReducingAnyKeyRow() {
        let layout = TurkishKeyboardLayout(width: 390, compactHeight: false)
        let rows = layout.letterRows.count + 1
        let writing = layout.height(rowCount: rows, showsPreview: false)
        let previewing = layout.height(rowCount: rows, showsPreview: true)
        XCTAssertEqual(previewing - writing, layout.previewHeight + TurkishKeyboardLayout.sectionSpacing)
    }
}
