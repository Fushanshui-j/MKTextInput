// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MKTextInput",
    platforms: [.iOS(.v16)],
    products: [.library(name: "MKTextInput", targets: ["MKTextInput"])],
    dependencies: [],
    targets: [
        .target(name: "MKTextInput", dependencies: [])
    ]
)
