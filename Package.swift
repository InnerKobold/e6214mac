// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "E621Browser",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "E621Browser", targets: ["E621Browser"])
    ],
    targets: [
        .executableTarget(
            name: "E621Browser",
            path: "Sources/E621Browser"
        )
    ]
)
