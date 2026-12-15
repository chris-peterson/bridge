// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Bridge",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Bridge", targets: ["Bridge"]),
    ],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm", from: "1.99.0"),
    ],
    targets: [
        .executableTarget(
            name: "Bridge",
            dependencies: [.product(name: "SwiftTerm", package: "SwiftTerm")],
            path: "Sources/Bridge"
        ),
        .testTarget(
            name: "BridgeTests",
            dependencies: ["Bridge"],
            path: "Tests/BridgeTests"
        ),
    ]
)
