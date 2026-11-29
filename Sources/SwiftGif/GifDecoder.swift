import Foundation
import Dispatch

/// A decoder for GIF files.
public final class GifDecoder {
    /// Plaintext label - identifies the current block as a plain text extension.
    static let code_plaintext_label: UInt8 = 0x01

    /// Extension introducer - identifies the Start of an extension block.
    static let code_extension_introducer: UInt8 = 0x21

    /// Image separator - identifies the start of an Image Descriptor.
    static let code_image_separator: UInt8 = 0x2C

    /// Trailer - This is a single-field block indicating the end of the GIF data
    /// stream.
    static let code_trailer: UInt8 = 0x38

    /// Graphic control label - identifies the current block as a Graphic Control
    /// Extension.
    static let code_graphic_control_label: UInt8 = 0xF9

    // Comment label - identifies the current block as a comment extension.
    static let code_comment_label: UInt8 = 0xFE

    /// Application extension label - identifies the current block as a Application
    /// Extension.
    static let code_application_extension_label: UInt8 = 0xFF

    public var gifHeader: GifHeader
    public var logicalScreenDescriptor: LogicalScreenDescriptor
    public var frameDelays: [Int] = []
    public var globalColorTable: ColorTable?
    public var netscapeExtension: NetscapeExtension?
    public var applicationExtensions: [ApplicationExtension] = []
    public var frames: [GifFrame] = []

    // Non-fatal errors raised during parsing.
    public var errors: [GifError] = []

    /// Initializes this GifDecoder's data based on the data in the given stream.
    /// `data` is expected to be a GIF file (87a or 89a) file format. Optionally,
    /// a max concurrent operation number can be passed to configure maximum
    /// number of threads enabled when decoding, or `1` to disable multithreading.
    public init(data: Data, maxConcurrent: Int? = nil) throws {
        let reader = ByteReaderStream(data: data)

        gifHeader = try GifHeader(inputStream: reader)
        logicalScreenDescriptor = try LogicalScreenDescriptor(inputStream: reader)

        if logicalScreenDescriptor.hasGlobalColorTable {
            globalColorTable = try ColorTable(inputStream: reader, numberOfColors: logicalScreenDescriptor.globalColorTableSize)
        }

        let pendingFrames = try readContents(inputStream: reader)
        let decoded =
            if maxConcurrent == 1 {
                try decodeFramesSynchronously(pendingFrames)
            } else {
                try decodeFrames(pendingFrames, maxConcurrent: maxConcurrent)
            }

        try processFrames(decoded)
    }

    func readContents(inputStream: ByteReaderStream) throws -> [DeferredFrameData] {
        var done = false
        var lastGce: GraphicControlExtension?

        var pendingFrames: [DeferredFrameData] = []

        while !done {
            if inputStream.isEof {
                errors.append(.unexpectedEnfOfFile)
                break
            }

            let code = try inputStream.readByte()

            switch code {
            case Self.code_image_separator:
                let pendingFrame = try readPendingFrame(inputStream: inputStream, lastGce: lastGce)

                pendingFrames.append(pendingFrame)

            case Self.code_extension_introducer:
                switch try inputStream.readByte() {
                case Self.code_plaintext_label:
                    DataBlock.skipBlocks(inputStream: inputStream)

                case Self.code_graphic_control_label:
                    lastGce = try GraphicControlExtension(inputStream: inputStream)

                case Self.code_comment_label:
                    DataBlock.skipBlocks(inputStream: inputStream)

                case Self.code_application_extension_label:
                    let backtracker = inputStream.makeBacktracker()

                    do {
                        let ext = try NetscapeExtension(inputStream: inputStream)
                        netscapeExtension = ext
                        applicationExtensions.append(ext)
                    } catch {
                        backtracker.backtrack()
                        let ext = try ApplicationExtension(inputStream: inputStream)
                        applicationExtensions.append(ext)
                    }

                default:
                    DataBlock.skipBlocks(inputStream: inputStream)
                }

            case Self.code_trailer:
                done = true

            case 0x00:
                break

            default:
                errors.append(GifError.unknownBlockIdentifier(Int(code)))
            }
        }

        return pendingFrames
    }

    func decodeFrames(_ pendingFrames: [DeferredFrameData], maxConcurrent: Int?) throws -> [DecodedDeferredFrameData] {
        let queue = OperationQueue()

        queue.qualityOfService = .background
        queue.maxConcurrentOperationCount = maxConcurrent ?? queue.maxConcurrentOperationCount

        var operations: [_DecodeOperation] = []

        for (index, pendingFrame) in pendingFrames.enumerated() {
            let op = _DecodeOperation(frameData: pendingFrame, index: index)
            operations.append(op)
            queue.addOperation(op)
        }

        queue.waitUntilAllOperationsAreFinished()

        return try operations.map { op in
            switch op.result {
            case .success(let decoded):
                return decoded

            case .failure(let error):
                throw error
            }
        }
    }

    func decodeFramesSynchronously(_ pendingFrames: [DeferredFrameData]) throws -> [DecodedDeferredFrameData] {
        var result: [DecodedDeferredFrameData] = []
        result.reserveCapacity(pendingFrames.count)

        for (i, pendingFrame) in pendingFrames.enumerated() {
            let decoded = try Self.decodeDeferredFrameData(pendingFrame, index: i)
            result.append(decoded)
        }

        return result
    }

    func processFrames(_ decodedFrames: [DecodedDeferredFrameData]) throws {
        var lastNoDisposalFrame: GifFrame?
        var lastGce: GraphicControlExtension?

        let defaultGct = GraphicControlExtension.defaultGce

        for (i, decodedFrame) in decodedFrames.enumerated() {
            let frame = try GifFrame(
                imageDescriptor: decodedFrame.imageDescriptor,
                logicalScreenDescriptor: logicalScreenDescriptor,
                globalColorTable: globalColorTable,
                localColorTable: decodedFrame.localColorTable,
                tableBasedImageData: decodedFrame.decodedData,
                graphicControlExtension: decodedFrame.graphicControlExtension ?? defaultGct,
                previousFrame: frames.last,
                previousFrameBut1: lastNoDisposalFrame,
                index: i
            )

            lastGce = decodedFrame.graphicControlExtension

            if let lastGce {
                if lastGce.disposalMethod == .doNotDispose || lastGce.disposalMethod == .notSpecified {
                    lastNoDisposalFrame = frame
                }
            } else {
                lastNoDisposalFrame = frame
            }

            frames.append(frame)
        }
    }

    func readPendingFrame(inputStream: ByteReaderStream, lastGce: GraphicControlExtension?) throws -> DeferredFrameData {
        let imageDescriptor = try ImageDescriptor(inputStream: inputStream)
        var localColorTable: ColorTable?

        if imageDescriptor.hasLocalColorTable {
            localColorTable = try ColorTable(inputStream: inputStream, numberOfColors: imageDescriptor.localColorTableSize)
        }

        let frameData = try inputStream.recordData { inputStream in
            try inputStream.advance(by: 1) // LZW minimum code size

            DataBlock.skipBlocks(inputStream: inputStream)
        }

        let pendingFrame = DeferredFrameData(
            graphicControlExtension: lastGce,
            localColorTable: localColorTable,
            imageDescriptor: imageDescriptor,
            data: frameData
        )

        // Setup frame delay
        if let lastGce {
            frameDelays.append(lastGce.delayTime)
        }

        return pendingFrame
    }

    static func decodeDeferredFrameData(_ frameData: DeferredFrameData, index: Int) throws -> DecodedDeferredFrameData {
        let inputStream = ByteReaderStream(data: frameData.data)

        let pixelCount = frameData.imageDescriptor.size.width * frameData.imageDescriptor.size.height
        if pixelCount == 0 {
            throw GifError.dataCorrupted("Found frame with no pixel data")
        }

        let tbid = try TableBasedImageData(inputStream: inputStream, pixelCount: pixelCount)
        if tbid.pixelIndices.isEmpty {
            throw GifError.dataCorrupted("Found frame (index: \(index)) with no pixel data")
        }

        return DecodedDeferredFrameData(
            graphicControlExtension: frameData.graphicControlExtension,
            localColorTable: frameData.localColorTable,
            imageDescriptor: frameData.imageDescriptor,
            decodedData: tbid
        )
    }

    struct DeferredFrameData: Sendable {
        var graphicControlExtension: GraphicControlExtension?
        var localColorTable: ColorTable?
        var imageDescriptor: ImageDescriptor
        var data: Data
    }

    struct DecodedDeferredFrameData: Sendable {
        var graphicControlExtension: GraphicControlExtension?
        var localColorTable: ColorTable?
        var imageDescriptor: ImageDescriptor
        var decodedData: TableBasedImageData
    }

    final class _DecodeOperation: Operation, @unchecked Sendable {
        let frameData: DeferredFrameData
        let index: Int

        var result: Result<DecodedDeferredFrameData, any Error> = .failure(GifError.unexpectedEnfOfFile)

        init(frameData: DeferredFrameData, index: Int) {
            self.frameData = frameData
            self.index = index
        }

        override func main() {
            do {
                let decoded = try GifDecoder.decodeDeferredFrameData(frameData, index: index)
                result = .success(decoded)
            } catch {
                result = .failure(error)
            }
        }
    }
}
