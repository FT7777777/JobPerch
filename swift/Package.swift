// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WFHScout",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "ScoutCore", targets: ["ScoutCore"])],
    targets: [
        // The search engine: readers, filters, ratings, storage. No UI, fully testable.
        .target(name: "ScoutCore", resources: [.copy("Resources")]),
        // The native SwiftUI app.
        .executableTarget(name: "WFHScout", dependencies: ["ScoutCore"]),
        .testTarget(name: "ScoutCoreTests", dependencies: ["ScoutCore"]),
    ]
)
