// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "InputMethodProduct",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [
        .library(name: "InputCore", targets: ["InputCore"])
    ],
    targets: [
        .target(name: "InputCore"),
        .testTarget(name: "InputCoreTests", dependencies: ["InputCore"])
    ]
)
