// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "VoiceTyper",
    platforms: [.macOS(.v13)],
    targets: [
        .systemLibrary(name: "CTinyASR"),
        .executableTarget(
            name: "VoiceTyper",
            dependencies: ["CTinyASR"],
            linkerSettings: [.unsafeFlags(["-L../vendor/tinyasr/target/release"]), .linkedLibrary("tinyasr")]
        ),
    ]
)
