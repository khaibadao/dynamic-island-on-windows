// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DynamicIsland",
    platforms: [.macOS(.v13)],
    targets: [
        // Everything that isn't screen: reading timetables, deadlines, timers… (tested)
        .target(name: "IslandCore", path: "Sources/IslandCore"),
        .executableTarget(name: "DynamicIsland", dependencies: ["IslandCore"], path: "Sources/DynamicIsland"),
        .testTarget(name: "IslandCoreTests", dependencies: ["IslandCore"], path: "Tests/IslandCoreTests"),
    ]
)
