// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ClaudeUsage",
    platforms: [.macOS(.v14)],
    dependencies: [
        // In-app updates. Pinned: bump deliberately after a release has been out for a while.
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.0"),
    ],
    targets: [
        .executableTarget(
            name: "ClaudeUsage",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/ClaudeUsage",
            swiftSettings: [.unsafeFlags(["-Osize"], .when(configuration: .release))],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks",   // inside the .app
                                            "-Xlinker", "-rpath", "-Xlinker", "@executable_path"])]                // swift run / .build
        ),
    ]
)
