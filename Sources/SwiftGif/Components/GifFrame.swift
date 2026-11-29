/// A single image frame from a GIF file.
public struct GifFrame: Sendable {
    /// Index of frame, starting from zero.
    public var index: Int

    /// Image data decoded from frame, in ARGB format.
    public var image: ImageData

    /// Delay, in hundredths of milliseconds (1/100), to wait while displaying
    /// this frame.
    public var delay: Int

    /// Whether this frame expects some sort of user input to progress.
    public var expectsUserInput: Bool

    /// Local color table, if present.
    public var localColorTable: ColorTable?

    /// The image descriptor for this frame.
    public var imageDescriptor: ImageDescriptor

    /// The computed background color for this frame.
    public var backgroundColor: Color

    /// The logical screen descriptor for the GIF file.
    public var logicalScreenDescriptor: LogicalScreenDescriptor

    /// A global color table allocated to this frame, if available.
    public var globalColorTable: ColorTable?

    /// The computed graphic control extension for this frame.
    public var graphicControlExtension: GraphicControlExtension

    init(
        index: Int,
        image: ImageData,
        delay: Int,
        expectsUserInput: Bool,
        localColorTable: ColorTable? = nil,
        imageDescriptor: ImageDescriptor,
        backgroundColor: Color,
        logicalScreenDescriptor: LogicalScreenDescriptor,
        globalColorTable: ColorTable? = nil,
        graphicControlExtension: GraphicControlExtension
    ) {
        self.index = index
        self.image = image
        self.delay = delay
        self.expectsUserInput = expectsUserInput
        self.localColorTable = localColorTable
        self.imageDescriptor = imageDescriptor
        self.backgroundColor = backgroundColor
        self.logicalScreenDescriptor = logicalScreenDescriptor
        self.globalColorTable = globalColorTable
        self.graphicControlExtension = graphicControlExtension
    }

    init(
        imageDescriptor: ImageDescriptor,
        logicalScreenDescriptor: LogicalScreenDescriptor,
        globalColorTable: ColorTable?,
        localColorTable: ColorTable?,
        tableBasedImageData: TableBasedImageData,
        graphicControlExtension: GraphicControlExtension,
        previousFrame: GifFrame?,
        previousFrameBut1: GifFrame?,
        index: Int
    ) throws {
        self.index = index
        self.logicalScreenDescriptor = logicalScreenDescriptor
        self.globalColorTable = globalColorTable
        self.graphicControlExtension = graphicControlExtension
        self.expectsUserInput = graphicControlExtension.expectsUserInput

        var activeColorTable: ColorTable
        if imageDescriptor.hasLocalColorTable, let localColorTable {
            self.localColorTable = localColorTable
            activeColorTable = localColorTable
        } else {
            activeColorTable =
                if let globalColorTable {
                    globalColorTable
                } else {
                    throw GifError.dataCorrupted("Found frame with no local color table in no global color table GIF file")
                }
        }

        let transparentColorIndex = graphicControlExtension.transparentColorIndex
        self.backgroundColor =
            if logicalScreenDescriptor.backgroundColorIndex == transparentColorIndex || !activeColorTable.intColors.indices.contains(transparentColorIndex) {
                Color.transparentBlack
            } else {
                activeColorTable.color(index: transparentColorIndex)
            }

        self.delay = graphicControlExtension.delayTime

        // Decode pixel data
        var baseImage = Self.getBaseImage(
            previousFrame: previousFrame,
            previousFrameBut1: previousFrameBut1,
            lsd: logicalScreenDescriptor,
            gce: graphicControlExtension,
            act: activeColorTable
        )

        // MARK: - Decode image
        Self.mergeImages(
            imageData: &baseImage,
            logicalScreenDescriptor: logicalScreenDescriptor,
            globalColorTable: globalColorTable,
            graphicControlExtension: graphicControlExtension,
            previousFrame: previousFrame,
            previousFrameBut1: previousFrameBut1,
            imageDescriptor: imageDescriptor,
            tbid: tableBasedImageData,
            activeColorTable: activeColorTable
        )

        self.imageDescriptor = imageDescriptor
        self.image = baseImage
    }

    static func mergeImages(
        imageData: inout ImageData,
        logicalScreenDescriptor: LogicalScreenDescriptor,
        globalColorTable: ColorTable?,
        graphicControlExtension: GraphicControlExtension,
        previousFrame: GifFrame?,
        previousFrameBut1: GifFrame?,
        imageDescriptor: ImageDescriptor,
        tbid: TableBasedImageData,
        activeColorTable: ColorTable
    ) {
        imageData.withUnsafeMutableUInt32Buffer { imageBuffer in
            tbid.pixelIndices.withUnsafeBytes { pixelIndices in
                activeColorTable.intColors.withUnsafeBufferPointer { colors in
                    let hasTransparent = graphicControlExtension.hasTransparentColor
                    let transparentColor = graphicControlExtension.transparentColorIndex

                    let logicalWidth = logicalScreenDescriptor.screenSize.width
                    let logicalHeight = logicalScreenDescriptor.screenSize.height

                    let imageX = imageDescriptor.position.x
                    let imageY = imageDescriptor.position.y
                    let imageWidth = imageDescriptor.size.width
                    let imageHeight = imageDescriptor.size.height

                    let numColors = activeColorTable.tableSize

                    if imageDescriptor.isInterlaced {
                        var pass = 1
                        var interlaceRowIncrement = 8
                        var interlaceRowNumber = 0

                        for i in 0..<imageHeight {
                            if interlaceRowNumber >= imageHeight {
                                pass += 1

                                switch pass {
                                case 2:
                                    interlaceRowNumber = 4

                                case 3:
                                    interlaceRowNumber = 2
                                    interlaceRowIncrement = 4

                                case 4:
                                    interlaceRowNumber = 1
                                    interlaceRowIncrement = 2

                                default:
                                    break
                                }
                            }

                            let pixelRowNumber = interlaceRowIncrement + imageY
                            interlaceRowNumber += interlaceRowIncrement

                            if pixelRowNumber >= logicalHeight {
                                continue
                            }

                            let k = pixelRowNumber * logicalWidth
                            var dx = k + imageX // Start of line in dest
                            let dlim = min(k + logicalWidth, dx + imageWidth) // End of dest line

                            var sx = i * imageWidth // Start of line in source

                            while dx < dlim {
                                let indexInColorTable = Int(pixelIndices[sx])
                                sx += 1

                                // Set this pixel's color if its index isn't the transparent color
                                // index, or if this frame doesn't have a transparent color
                                if !hasTransparent || indexInColorTable != transparentColor {
                                    if indexInColorTable < numColors {
                                        imageBuffer[dx] = colors[indexInColorTable]
                                    }
                                }

                                dx += 1
                            }
                        }
                    } else {
                        for i in 0..<imageHeight {
                            let pixelRowNumber = i + imageY
                            if pixelRowNumber >= logicalHeight {
                                break
                            }

                            let k = pixelRowNumber * logicalWidth
                            var dx = k + imageX // Start of line in dest
                            let dlim = min(k + logicalWidth, dx + imageWidth) // End of dest line

                            var sx = i * imageWidth // Start of line in source

                            while dx < dlim {
                                let indexInColorTable = Int(pixelIndices[sx])
                                sx += 1

                                // Set this pixel's color if its index isn't the transparent color
                                // index, or if this frame doesn't have a transparent color
                                if !hasTransparent || indexInColorTable != transparentColor {
                                    if indexInColorTable < numColors {
                                        imageBuffer[dx] = colors[indexInColorTable]
                                    }
                                }

                                dx += 1
                            }
                        }
                    }
                }
            }
        }
    }

    static func getBaseImage(
        previousFrame: GifFrame?,
        previousFrameBut1: GifFrame?,
        lsd: LogicalScreenDescriptor,
        gce: GraphicControlExtension,
        act: ColorTable
    ) -> ImageData {
        var previousDisposalMethod: GraphicControlExtension.DisposalMethod

        if let previousFrame {
            previousDisposalMethod = previousFrame.graphicControlExtension.disposalMethod

            if previousDisposalMethod == .restoreToPrevious && previousFrameBut1 == nil {
                previousDisposalMethod = .restoreToBackgroundColor
            }
        } else {
            previousDisposalMethod = .notSpecified
        }

        switch previousDisposalMethod {
        case .notSpecified, .doNotDispose:
            return previousFrame?.image.copy() ?? ImageData(size: lsd.screenSize)

        case .restoreToBackgroundColor:
            guard let previousFrame else {
                return ImageData(size: lsd.screenSize)
            }

            let act = previousFrame.localColorTable ?? previousFrame.globalColorTable ?? act
            let backgroundColorIndex = previousFrame.logicalScreenDescriptor.backgroundColorIndex
            let transparentColorIndex = previousFrame.graphicControlExtension.transparentColorIndex

            var backgroundColor: Color
            if backgroundColorIndex == transparentColorIndex {
                backgroundColor = .transparentBlack
            } else {
                if backgroundColorIndex < act.tableSize {
                    backgroundColor = act.color(index: backgroundColorIndex)
                } else {
                    backgroundColor = .black
                }

                // Adjust transparency
                backgroundColor.alpha = 0
            }

            let colorArgb = backgroundColor.asARGB
            var baseImage = previousFrame.image.copy()

            if previousFrame.imageDescriptor.position == Point.zero && previousFrame.imageDescriptor.size == lsd.screenSize {
                baseImage.fill(argb: colorArgb)
            } else {
                let startX = previousFrame.imageDescriptor.position.x

                let minY = previousFrame.imageDescriptor.position.y
                let maxY = previousFrame.imageDescriptor.position.y + previousFrame.imageDescriptor.size.height

                let imageWidth = baseImage.size.width
                let width = min(previousFrame.imageDescriptor.size.width, imageWidth - startX)

                baseImage.withUnsafeMutableUInt32Buffer { pointer in
                    for y in minY..<maxY {
                        let offset = startX + y * imageWidth

                        pointer[offset..<(offset + width)].update(repeating: colorArgb)
                    }
                }
            }

            return baseImage

        case .restoreToPrevious:
            return previousFrameBut1?.image.copy()
                ?? previousFrame?.image.copy()
                ?? ImageData(size: lsd.screenSize)
        }
    }
}
