// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "InVoiceCore", products: [.library(name: "InVoiceCore", targets: ["InVoiceCore"])], targets: [.target(name: "InVoiceCore", path: "Sources"), .testTarget(name: "CoreTests", dependencies: ["InVoiceCore"], path: "Tests", resources: [.copy("Fixtures")])])
