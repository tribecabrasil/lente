// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Lente",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Lente", path: "Sources/Lente"),
        .testTarget(name: "LenteTests", dependencies: ["Lente"], path: "Tests/LenteTests"),
    ]
)
