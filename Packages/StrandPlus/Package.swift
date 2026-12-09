// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "StrandPlus",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "StrandPlus", targets: ["StrandPlus"])],
    dependencies: [
        .package(path: "../WhoopProtocol"),
        .package(path: "../WhoopStore"),
        .package(path: "../StrandAnalytics"),
    ],
    targets: [
        .target(name: "StrandPlus", dependencies: ["WhoopProtocol", "WhoopStore", "StrandAnalytics"]),
        .testTarget(name: "StrandPlusTests", dependencies: ["StrandPlus", "WhoopProtocol", "WhoopStore", "StrandAnalytics"]),
    ]
)
