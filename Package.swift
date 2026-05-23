// swift-tools-version: 6.3

import PackageDescription

let package = Package(
    name: "GitHubDiffViewer",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .executable(name: "GitHubDiffViewer", targets: ["GitHubDiffViewer"])
    ],
    targets: [
        .executableTarget(
            name: "GitHubDiffViewer",
            path: "Sources/GitHubDiffViewer"
        ),
        .testTarget(
            name: "GitHubDiffViewerTests",
            dependencies: ["GitHubDiffViewer"]
        )
    ]
)
