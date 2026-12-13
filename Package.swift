// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "FullQuit",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "FullQuitCore", targets: ["FullQuitCore"]),
        .executable(name: "FullQuit", targets: ["FullQuit"])
    ],
    targets: [
        .target(
            name: "FullQuitCore",
            path: "Sources/FullQuitCore"
        ),
        .executableTarget(
            name: "FullQuit",
            dependencies: ["FullQuitCore"],
            path: "Sources/FullQuit"
        ),
        .executableTarget(
            name: "FullQuitCoreTests",
            dependencies: ["FullQuitCore"],
            path: "Tests/FullQuitCoreTests"
        )
    ]
)
