import Foundation
import XCTest
@testable import SwiftGif

class GifDecoderTests: XCTestCase {
    func testLoadTestImages() throws {
        let folder = testImagePath
        let contents = try FileManager.default.contentsOfDirectory(atPath: folder)

        for entry in contents where entry.hasSuffix(".gif") {
            print("Decoding \(entry)...")

            let data = try Data(contentsOf: URL(fileURLWithPath: (folder as NSString).appendingPathComponent(entry)))

            do {
                _ = try GifDecoder(data: data)
            } catch {
                XCTFail("Error decoding file \(entry): \(error)")
            }

            print("Successfully decoded \(entry)!")
        }
    }
}
