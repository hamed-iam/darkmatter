// swift-tools-version: 6.0
import PackageDescription

var products: [Product] = [
    .library(name: "DarkMatterCore", targets: ["DarkMatterCore"]),
    .executable(name: "dmctl", targets: ["dmctl"]),
]

var targets: [Target] = [
    // Platform-neutral Mattermost protocol, sync engine and state store.
    // Builds on macOS, Linux and Windows with no third-party dependencies.
    .target(
        name: "DarkMatterCore",
        path: "Sources/DarkMatterCore",
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),

    // Small headless client used for end-to-end tests and scripting.
    .executableTarget(
        name: "dmctl",
        dependencies: ["DarkMatterCore"],
        path: "Sources/dmctl",
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),

    .testTarget(
        name: "DarkMatterCoreTests",
        dependencies: ["DarkMatterCore"],
        path: "Tests/DarkMatterCoreTests",
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
]

#if os(macOS)
products.append(.executable(name: "DarkMatter", targets: ["DarkMatterApp"]))
targets.append(
    // Native macOS client (SwiftUI + AppKit).
    .executableTarget(
        name: "DarkMatterApp",
        dependencies: ["DarkMatterCore"],
        path: "Sources/DarkMatterApp",
        resources: [.copy("Resources/logo.png")],
        swiftSettings: [.swiftLanguageMode(.v5)]
    )
)
#endif

let package = Package(
    name: "DarkMatter",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14),
    ],
    products: products,
    targets: targets
)
