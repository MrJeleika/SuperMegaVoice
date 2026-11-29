// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "SuperMegaVoice",
    platforms: [.macOS(.v14)],
    dependencies: [
        // traits: [] drops FluidAudio's TTS and diarization code and does not link its prebuilt Rust library.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.3", traits: [])
    ],
    targets: [
        // No dependencies, on purpose: third-party code runs only in the transcriber XPC service.
        .executableTarget(name: "SuperMegaVoice", swiftSettings: [.defaultIsolation(MainActor.self)]),
        .executableTarget(
            name: "SuperMegaVoiceTranscriber",
            dependencies: [.product(name: "FluidAudio", package: "FluidAudio")]
        ),
        // The only process with network access, and the only one outside the sandbox: it replaces the app bundle.
        .executableTarget(name: "SuperMegaVoiceUpdater"),
        .testTarget(
            name: "SuperMegaVoiceTests",
            dependencies: ["SuperMegaVoice", "SuperMegaVoiceTranscriber", "SuperMegaVoiceUpdater"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
