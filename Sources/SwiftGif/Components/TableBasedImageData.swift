import Foundation

struct TableBasedImageData: Sendable {
    static let maxStackSize = 4096
    static let nullCode = -1

    var pixelIndices: Data

    init(inputStream: ByteReaderStream, pixelCount: Int) throws {
        pixelIndices = Data(count: pixelCount)

        var datum = 0 // Temporary storage for codes read from the input stream
        var meaningfulBitsInDatum = 0 // Number of bits of useful information held in the datum variable
        var firstCode = 0 // First code read from the stream since last clear code
        var indexInDataBlock = 0

        // Number of bytes still to be extracted from the current data block
        var bytesToExtract = 0

        var prefix: [4096 of UInt16] = .init(repeating: 0)
        var suffix: [4096 of UInt8] = .init(repeating: 0)
        var pixelStack: [4096 of UInt8] = .init(repeating: 0)
        var pixelStackIndex = 0

        let lzwMinimumCodeSize = Int(try inputStream.readByte())
        if lzwMinimumCodeSize < 2 || lzwMinimumCodeSize > 12 || inputStream.isEof {
            throw GifError.dataCorrupted()
        }

        let clearCode = Self.getClearCode(lzwMinimumCodeSize)
        let endOfInformation = Self.getEndOfInformation(lzwMinimumCodeSize)
        var nextAvailableCode = clearCode &+ 2 // The next code to be added to the dictionary
        var previousCode = Self.nullCode
        var currentCodeSize = Self.getInitialCodeSize(lzwMinimumCodeSize)
        var codeMask = Self.getMaximumPossibleCode(currentCodeSize)

        var code = 0
        while code < clearCode {
            suffix[unchecked: code] = UInt8(code)
            code &+= 1
        }

        // MARK: - Decompress LZW image data

        // Initialize the block to an empty data block. This will be overwritten
        // first time through the loop with a data block read from the input
        // stream.
        var pixelIndicesPointer = pixelIndices.mutableSpan
        var pixelIndex = 0

        let dataPointer = inputStream.data.bytes
        var offset = 1

        repeat {
            // There are no pixels in the stack at the moment so...
            if meaningfulBitsInDatum < currentCodeSize {
                // Then we don't have enough bits in the datum to make a code;
                // we need to get some more from the current data block, or
                // we may need to read another data block from the stream
                if bytesToExtract == 0 {
                    // Then we've extracted all the bytes from the current
                    // data block, so...
                    let expectedCount = Int(dataPointer[unchecked: offset])
                    offset += 1

                    bytesToExtract = min(offset + expectedCount, inputStream.count) - offset

                    // Point to the first byte in the new data block
                    indexInDataBlock = 0

                    if expectedCount < bytesToExtract {
                        // Then we've reached the end of the stream prematurely
                        break
                    }

                    if bytesToExtract == 0 {
                        // Then it's a block terminator, end of image data
                        // (this is a data block other than the first one)
                        break
                    }
                }

                // Append the contents of the current byte in the data block
                // to the beginning of the datum
                datum |= Int(dataPointer[unchecked: offset]) &<< meaningfulBitsInDatum
                offset += 1

                // So we've now got 8 more bits of information in the datum.
                meaningfulBitsInDatum &+= 8

                // Point to the next byte in the data block
                indexInDataBlock &+= 1

                // We've got one less byte still to read from the data block
                // now.
                bytesToExtract &-= 1

                // And carry on reading through the data block
                continue
            }

            // Get the least significant bits from the read datum, up to the
            // maximum allowed by the current code size.
            code = datum & codeMask

            // Drop the bits we've just extracted from the datum
            datum &>>= currentCodeSize

            // Reduce the count of meaningful bits held in the datum
            meaningfulBitsInDatum &-= currentCodeSize

            if code == endOfInformation {
                // We've reached an explicit marker for the end of the image
                // data
                break
            }

            if code > nextAvailableCode {
                // We expect the code to be either one which is already in
                // the dictionary, or the next available one to be added. If
                // it's neither of these then abandon processing of the image.
                throw GifError.dataCorrupted()
            }

            if code == clearCode {
                // We can get a clear code at any point in the image data,
                // this is an instruction to reset the decoder and empty the
                // dictionary of codes.
                currentCodeSize = Self.getInitialCodeSize(lzwMinimumCodeSize)
                codeMask = Self.getMaximumPossibleCode(currentCodeSize)
                nextAvailableCode = Self.getClearCode(lzwMinimumCodeSize) &+ 2
                previousCode = Self.nullCode

                // Carry on reading from the input stream
                continue
            }

            if previousCode == Self.nullCode {
                if code >= Self.maxStackSize {
                    throw GifError.dataCorrupted()
                }

                // This is the first code read since the start of the image
                // data or the most recent clear code.
                // There's no previously read code in memory yet, so get pixel
                // index for the current code and add it to the stack.
                pixelStack[unchecked: pixelStackIndex] = suffix[unchecked: code]
                pixelStackIndex &+= 1
                previousCode = code
                firstCode = code

                // And carry on to the next pixel
                continue
            }

            let inCode = code
            if code == nextAvailableCode {
                pixelStack[unchecked: pixelStackIndex] = UInt8(truncatingIfNeeded: firstCode)
                pixelStackIndex &+= 1
                code = previousCode
            }

            while code > clearCode {
                pixelStack[unchecked: pixelStackIndex] = suffix[unchecked: code]
                pixelStackIndex &+= 1
                code = Int(prefix[unchecked: code])
            }

            let newFirstCode = suffix[unchecked: code]
            firstCode = Int(newFirstCode)

            // Since the value is going to be popped right away, just insert it
            // directly into the pixel indices output array.
            pixelIndicesPointer[unchecked: pixelIndex] = newFirstCode
            pixelIndex &+= 1

            // Pop all the pixels currently on the stack off, and add them to the
            // return value
            while pixelStackIndex > 0 {
                pixelStackIndex &-= 1
                pixelIndicesPointer[unchecked: pixelIndex] = pixelStack[unchecked: pixelStackIndex]
                pixelIndex &+= 1
            }

            // This fix is based off of ImageSharp's LzwDecoder.cs:
            // https://github.com/SixLabors/ImageSharp/blob/8899f23c1ddf8044d4dea7d5055386f684120761/src/ImageSharp/Formats/Gif/LzwDecoder.cs

            // Fix for Gifs that have 'deferred clear code' as per here:
            // https://bugzilla.mozilla.org/show_bug.cgi?id=55918
            if nextAvailableCode < Self.maxStackSize {
                prefix[unchecked: nextAvailableCode] = UInt16(truncatingIfNeeded: previousCode)
                suffix[unchecked: nextAvailableCode] = UInt8(truncatingIfNeeded: firstCode)
                nextAvailableCode &+= 1

                // We've reached the largest code possible for this size
                if nextAvailableCode & codeMask == 0 && nextAvailableCode < Self.maxStackSize {
                    // So increase the code size by 1
                    currentCodeSize &+= 1
                    codeMask = Self.getMaximumPossibleCode(currentCodeSize)
                }
            }

            previousCode = inCode
        } while pixelIndex < pixelCount

        if pixelIndex < pixelCount {
            throw GifError.dataCorrupted()
        }
    }

    // A special Clear code is defined which resets all compression /
    // decompression parameters and tables to a start-up state.
    // The value of this code is 2 ^ code size.
    // For example if the code size indicated was 4 (image was 4 bits/pixel)
    // the Clear code value would be 16 (10000 binary).
    // The Clear code can appear at any point in the image data stream and
    // therefore requires the LZW algorithm to process succeeding codes as
    // if a new data stream was starting.
    // Encoders should output a Clear code as the first code of each image
    // data stream.
    static func getClearCode<Integer: BinaryInteger>(_ lzwMinimumCodeSize: Integer) -> Integer {
        1 << lzwMinimumCodeSize
    }

    // Gets the size in bits of the first code to add to the dictionary.
    static func getInitialCodeSize<Integer: BinaryInteger>(_ lzwMinimumCodeSize: Integer) -> Integer {
        lzwMinimumCodeSize + 1
    }

    // Gets the code which explicitly marks the end of the image data in the stream.
    static func getEndOfInformation<Integer: BinaryInteger>(_ lzwMinimumCodeSize: Integer) -> Integer {
        getClearCode(lzwMinimumCodeSize) + 1
    }

    // Gets the highest possible code for the supplied code size - when
    // all bits in the code are set to 1.
    // This is used as a bitmask to extract the correct number of least
    // significant bits from the datum to form a code.
    static func getMaximumPossibleCode<Integer: BinaryInteger>(_ currentCodeSize: Integer) -> Integer {
        (1 << currentCodeSize) - 1
    }
}
