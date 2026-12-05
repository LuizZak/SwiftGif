import XCTest

@testable import SwiftGif

class ColorTests: XCTestCase {
    func testInit() {
        let color = Color(hex: 0x11223344)

        XCTAssertEqual(color.alpha, 0x11)
        XCTAssertEqual(color.red, 0x22)
        XCTAssertEqual(color.green, 0x33)
        XCTAssertEqual(color.blue, 0x44)
    }

    func testAsARGB() {
        let color = Color(hex: 0x11223344)

        XCTAssertEqual(color.asARGB, 0x11223344)
    }

    func testAsBGRA() {
        let color = Color(hex: 0x11223344)

        XCTAssertEqual(color.asBGRA, 0x44332211)
    }
}
