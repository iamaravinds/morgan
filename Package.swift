// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Morgan",
    platforms: [.macOS(.v14)],
    targets: [
        // sqlite-vec (Apache-2.0/MIT, https://github.com/asg017/sqlite-vec): a vector database inside SQLite, compiled into
        // Morgan and registered as an auto-extension, so the day map's embeddings get real nearest-neighbour queries
        // without a server.
        .target(
            name: "CSQLiteVec",
            path: "Sources/CSQLiteVec",
            cSettings: [.define("SQLITE_CORE"), .define("SQLITE_VEC_STATIC"), .unsafeFlags(["-w"])]
        ),
        .executableTarget(
            name: "Morgan",
            dependencies: ["CSQLiteVec"],
            path: "Sources/Morgan",
            linkerSettings: [.linkedLibrary("sqlite3")]
        )
    ],
    swiftLanguageVersions: [.v5]
)
