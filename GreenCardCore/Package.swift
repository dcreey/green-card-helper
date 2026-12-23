// swift-tools-version:5.9
// The app's rules and date calculations, with no UI, so they can be unit-tested on a Mac (`swift test`) without a simulator.
import PackageDescription

let package = Package(
    name: "GreenCardCore",
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GreenCardCore", targets: ["GreenCardCore"])],
    targets: [
        .target(name: "GreenCardCore", resources: [.process("Resources")]),
        .testTarget(name: "GreenCardCoreTests", dependencies: ["GreenCardCore"])
    ]
)
