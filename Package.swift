// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Morgan",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Morgan",
            path: "Sources/Morgan"
        )
    ],
    swiftLanguageVersions: [.v5]
)
