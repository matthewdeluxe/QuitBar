// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "QuitBar",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "QuitBar",
            path: "Sources/QuitBar",
            linkerSettings: [.linkedFramework("Carbon")]
        )
    ]
)
