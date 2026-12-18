// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "Parley",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Parley", targets: ["Parley"])],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", from: "0.9.0"),
        // Speech recognition only: no text-to-speech or speaker diarization.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", from: "0.18.7", traits: []),
    ],
    targets: [
        .executableTarget(
            name: "Parley",
            dependencies: [
                .product(name: "WhisperKit", package: "WhisperKit"),
                .product(name: "FluidAudio", package: "FluidAudio"),
            ],
            path: "Sources/Parley",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
