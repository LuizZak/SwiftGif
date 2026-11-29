/// A global or local color table which forms part of a GIF data stream.
public struct ColorTable: Sendable {
    /// Gets the entire color table stored in this color table.
    public var intColors: [UInt32]

    /// Gets the length of this color table.
    @inlinable
    public var tableSize: Int {
        intColors.count
    }

    init(inputStream: ByteReaderStream, numberOfColors: Int) throws {
        if numberOfColors < 0 || numberOfColors > 256 {
            throw GifError.dataCorrupted("Expected number of colors to be between 0 and 256, found \(numberOfColors)")
        }

        let bytesExpected = numberOfColors * 3

        if inputStream.remainingBytes < bytesExpected {
            throw GifError.dataCorrupted("Data too short for expected color table of size \(numberOfColors)")
        }

        let buffer = try inputStream.readData(length: bytesExpected)

        intColors = .init(repeating: 0, count: numberOfColors)

        var j = 0
        for i in 0..<numberOfColors {
            let r = buffer[buffer.startIndex + j]
            let g = buffer[buffer.startIndex + j + 1]
            let b = buffer[buffer.startIndex + j + 2]

            j += 3

            intColors[i] = 0xFF000000 | (UInt32(r) << 16) | (UInt32(g) << 8) | UInt32(b)
        }
    }

    /// Gets the color at a specified index in this color table as a ARGB integer.
    @inlinable
    public func colorInt(index: Int) -> UInt32 {
        intColors[index]
    }

    /// Gets the color at a specified index in this color table.
    @inlinable
    public func color(index: Int) -> Color {
        return Color(hex: colorInt(index: index))
    }
}
