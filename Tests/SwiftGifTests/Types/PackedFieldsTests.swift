import XCTest

@testable import SwiftGif

class PackedFieldsTests: XCTestCase {
    func testEphemeral() {
        let sut = PackedFields(data: 0)

        XCTAssertEqual(sut.bits, 0)
    }

    func testInitWithInteger() {
        let value = 0b0001_1110
        let sut = PackedFields(data: value)

        XCTAssertEqual(sut.bits, 0b0001_1110)
    }

    func testGetBit() {
        let value = 0b0001_1010
        let sut = PackedFields(data: value)

        XCTAssertEqual(sut.getBit(at: 0), false)
        XCTAssertEqual(sut.getBit(at: 1), false)
        XCTAssertEqual(sut.getBit(at: 2), false)
        XCTAssertEqual(sut.getBit(at: 3), true)
        XCTAssertEqual(sut.getBit(at: 4), true)
        XCTAssertEqual(sut.getBit(at: 5), false)
        XCTAssertEqual(sut.getBit(at: 6), true)
        XCTAssertEqual(sut.getBit(at: 7), false)
    }

    func testGetBits() {
        let value = 0b0001_1010
        let sut = PackedFields(data: value)

        XCTAssertEqual(sut.getBits(index: 0, length: 4), 0b0001)
        XCTAssertEqual(sut.getBits(index: 1, length: 4), 0b0011)
        XCTAssertEqual(sut.getBits(index: 2, length: 4), 0b0110)
        XCTAssertEqual(sut.getBits(index: 3, length: 4), 0b1101)
        XCTAssertEqual(sut.getBits(index: 4, length: 4), 0b1010)
    }

    func testGetBits_zeroLength() {
        let value = 0b1111_1111
        let sut = PackedFields(data: value)

        XCTAssertEqual(sut.getBits(index: 0, length: 0), 0)
        XCTAssertEqual(sut.getBits(index: 1, length: 0), 0)
        XCTAssertEqual(sut.getBits(index: 2, length: 0), 0)
        XCTAssertEqual(sut.getBits(index: 3, length: 0), 0)
        XCTAssertEqual(sut.getBits(index: 4, length: 0), 0)
        XCTAssertEqual(sut.getBits(index: 5, length: 0), 0)
        XCTAssertEqual(sut.getBits(index: 6, length: 0), 0)
        XCTAssertEqual(sut.getBits(index: 7, length: 0), 0)
    }
}
