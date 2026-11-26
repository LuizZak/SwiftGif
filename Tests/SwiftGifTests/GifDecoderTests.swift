import Foundation
import XCTest
@testable import SwiftGif

class GifDecoderTests: XCTestCase {
    func testLoadTestImages() throws {
        let folder = testImagePath
        let contents = try FileManager.default.contentsOfDirectory(atPath: folder)

        measure {
            do {
                for entry in contents where entry.hasSuffix(".gif") {
                    let data = try Data(contentsOf: URL(fileURLWithPath: (folder as NSString).appendingPathComponent(entry)))

                    _ = try GifDecoder(data: data)
                }
            } catch {
                XCTFail("Unexpected error: \(error)")
            }
        }
    }
}
