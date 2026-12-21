// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NppMac",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "NppMac",
            path: "Sources/NppMac",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
