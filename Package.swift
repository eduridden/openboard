// swift-tools-version: 6.4
import PackageDescription

// BoardKit is plain Swift (data and rules). On top of it are OpenBoard, the SwiftUI app, and openboard-mcp, the server
// that AI agents read and change the board through.
var targets: [Target] = [
    .target(name: "BoardKit"),
    .testTarget(name: "BoardKitTests", dependencies: ["BoardKit"], resources: [.copy("Fixtures")]),
    .executableTarget(name: "openboard-mcp", dependencies: ["BoardKit"]),
    .testTarget(name: "AgentTests", dependencies: ["openboard-mcp"]),
]

#if os(macOS)
targets.append(
    .executableTarget(
        name: "OpenBoard",
        dependencies: ["BoardKit"],
        swiftSettings: [.defaultIsolation(MainActor.self)]
    )
)
#endif

let package = Package(
    name: "OpenBoard",
    platforms: [.macOS("27.0")],
    targets: targets,
    swiftLanguageModes: [.v6]
)
