// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ChilpCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "ChilpCore", targets: ["ChilpCore"]),
    ],
    targets: [
        .target(name: "ChilpCore"),
        .testTarget(name: "ChilpCoreTests", dependencies: ["ChilpCore"]),
    ]
)
