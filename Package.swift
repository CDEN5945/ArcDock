// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ArcDock",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "ArcDock", targets: ["ArcDockApp"]),
        .library(name: "ArcDockCore", targets: ["ArcDockCore"])
    ],
    targets: [
        .target(name: "ArcDockCore", path: "ArcDock/Core"),
        .executableTarget(
            name: "ArcDockApp",
            dependencies: ["ArcDockCore"],
            path: "ArcDock",
            exclude: ["Core"],
            sources: ["App", "Shared", "Tools"],
            resources: [.process("Resources")]
        ),
        .testTarget(name: "ArcDockTests", dependencies: ["ArcDockCore"], path: "Tests/Unit")
    ]
)
