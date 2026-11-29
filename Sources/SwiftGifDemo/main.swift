import SwiftGif
import Foundation

guard ProcessInfo.processInfo.arguments.count == 2 else {
    fatalError("Expected gif file as first argument")
}

let path = ProcessInfo.processInfo.arguments[1]

print("Decoding file @ \(path)...")

let fileData = try Data(contentsOf: URL(fileURLWithPath: path))

let sw = Stopwatch.start()

let decoder = try GifDecoder(data: fileData)

let time = sw.stop()

print("Decoded \(decoder.frames.count) frames in \(time)s")
