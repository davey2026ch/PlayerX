// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PlayerX",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "PlayerX", targets: ["PlayerX"])
    ],
    targets: [
        .executableTarget(
            name: "PlayerX",
            path: "Sources/PlayerX"
        )
    ]
)
