import Foundation

/// Holds image data information as a series of ARGB color values in a data stream.
public struct ImageData: Sendable {
    public let size: Size
    private(set) var data: Data

    /// Initializes a new blank image, with the given size, with all data values
    /// initialized to zero.
    public init(size: Size) {
        let data = Data(count: size.width * size.height * 4)

        self.init(size: size, data: data)
    }

    private init(size: Size, data: Data) {
        self.size = size
        self.data = data
    }

    /// Makes a fresh copy of this image data, with independent pixel data information.
    public func copy() -> ImageData {
        ImageData(size: size, data: data)
    }

    public mutating func withUnsafeMutableBytes(_ closure: (_ pointer: UnsafeMutableRawBufferPointer) -> Void) {
        data.withUnsafeMutableBytes { pointer in
            closure(pointer)
        }
    }

    @inlinable
    public mutating func withUnsafeMutableUInt32Buffer(_ closure: (_ pointer: UnsafeMutableBufferPointer<UInt32>) -> Void) {
        withUnsafeMutableBytes { pointer in
            pointer.withMemoryRebound(to: UInt32.self) { buffer in
                closure(buffer)
            }
        }
    }

    /// Fills a given row of pixel data with a given color.
    mutating func fillRow(x: Int, y: Int, width: Int, argb: UInt32) {
        let width = min(width, self.size.width - x)
        let offset = x + y * size.width

        withUnsafeMutableUInt32Buffer { buffer in
            buffer[offset..<(offset + width)].update(repeating: argb)
        }
    }

    /// Fills the entire data buffer with a given ARGB color value.
    mutating func fill(argb: UInt32) {
        withUnsafeMutableUInt32Buffer { buffer in
            buffer.update(repeating: UInt32(argb))
        }
    }

    /// Fills the entire data buffer with a given Color value.
    mutating func fill(color: Color) {
        fill(argb: color.asARGB)
    }
}
