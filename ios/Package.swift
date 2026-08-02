// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "GarminMedtronicBridgeCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "BridgeCore", targets: ["BridgeCore"]),
        .executable(name: "BridgeCoreChecks", targets: ["BridgeCoreChecks"])
    ],
    targets: [
        .target(name: "BridgeCore"),
        .executableTarget(name: "BridgeCoreChecks", dependencies: ["BridgeCore"])
    ]
)
