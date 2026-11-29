// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PokerTrainer",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "PokerCore",
            targets: ["PokerCore"]
        ),
        .executable(
            name: "PokerTrainer",
            targets: ["PokerTrainer"]
        )
    ],
    targets: [
        .target(
            name: "PokerCore",
            path: "Sources/PokerCore"
        ),
        .executableTarget(
            name: "PokerTrainer",
            dependencies: ["PokerCore"],
            path: "Sources/PokerTrainer"
        ),
        .testTarget(
            name: "PokerCoreTests",
            dependencies: ["PokerCore"],
            path: "Tests/PokerCoreTests"
        )
    ]
)
