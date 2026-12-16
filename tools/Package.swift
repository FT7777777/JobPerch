// swift-tools-version:5.9
// Maintenance tools for JobPerch's shared company list. They run on GitHub's Linux machines (see .github/workflows).
import PackageDescription

let package = Package(
    name: "scout-tools",
    targets: [
        .executableTarget(name: "scout-tools", path: "Sources/scout-tools"),
    ]
)
