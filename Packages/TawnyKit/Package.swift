// swift-tools-version: 6.0
import PackageDescription

/// Dependencies only point downwards:
/// TawnyFeatures → TawnyDesign + TawnyCore → TawnyGit
let package = Package(
    name: "TawnyKit",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "TawnyGit", targets: ["TawnyGit"]),
        .library(name: "TawnyCore", targets: ["TawnyCore"]),
        .library(name: "TawnyDesign", targets: ["TawnyDesign"]),
        .library(name: "TawnyFeatures", targets: ["TawnyFeatures"]),
    ],
    targets: [
        .target(name: "TawnyGit"),
        .target(name: "TawnyCore", dependencies: ["TawnyGit"]),
        .target(name: "TawnyDesign"),
        .target(name: "TawnyFeatures", dependencies: ["TawnyGit", "TawnyCore", "TawnyDesign"]),
        // Shared fixtures (throwaway repos and remotes). Not a product, so the app never links it.
        .target(name: "TawnyTestSupport", dependencies: ["TawnyGit"], path: "Tests/TawnyTestSupport"),
        .testTarget(name: "TawnyGitTests", dependencies: ["TawnyGit", "TawnyTestSupport"]),
        .testTarget(name: "TawnyCoreTests", dependencies: ["TawnyCore", "TawnyTestSupport"]),
        .testTarget(name: "TawnyDesignTests", dependencies: ["TawnyDesign"]),
        .testTarget(name: "TawnyFeaturesTests", dependencies: ["TawnyFeatures", "TawnyCore", "TawnyGit", "TawnyTestSupport"]),
    ]
)
