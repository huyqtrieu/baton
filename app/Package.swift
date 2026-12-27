// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "BatonApp",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "BatonKit"),
        .executableTarget(name: "Baton", dependencies: ["BatonKit"]),
        .testTarget(name: "BatonKitTests", dependencies: ["BatonKit"], resources: [.copy("Fixtures")]),
        .testTarget(name: "BatonAppTests", dependencies: ["Baton", "BatonKit"]),
    ]
)
