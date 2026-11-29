// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "SwiftGif",
    products: [
        .library(
            name: "SwiftGif",
            targets: ["SwiftGif"]
        )
    ],
    targets: [
        .target(
            name: "SwiftGif"
        ),
        .executableTarget(
            name: "SwiftGifDemo",
            dependencies: [
                "SwiftGif",
            ]
        ),
        .testTarget(
            name: "SwiftGifTests",
            dependencies: ["SwiftGif"],
            exclude: [
                "TestImages",
            ]
        ),
    ]
)
