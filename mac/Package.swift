// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TandemDesk",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "TandemCore"),
        .executableTarget(name: "TandemDesk", dependencies: ["TandemCore"]),
        .executableTarget(name: "TandemProbe", dependencies: ["TandemCore"]),
        .testTarget(name: "TandemCoreTests", dependencies: ["TandemCore"]),
    ]
)
