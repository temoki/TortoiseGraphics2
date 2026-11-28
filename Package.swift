// swift-tools-version: 6.4
import PackageDescription

var products: [Product] = [
    .library(name: "TortoiseCore", targets: ["TortoiseCore"]),
    .library(name: "TortoiseSVG", targets: ["TortoiseSVG"]),
    .library(name: "TortoiseGCode", targets: ["TortoiseGCode"]),
]

var targets: [Target] = [
    .target(name: "TortoiseCore"),
    .target(
        name: "TortoiseSVG",
        dependencies: ["TortoiseCore"]
    ),
    .target(
        name: "TortoiseGCode",
        dependencies: ["TortoiseCore"]
    ),
    .target(
        name: "TortoiseTestSupport",
        dependencies: ["TortoiseCore"],
        path: "Tests/TortoiseTestSupport"
    ),
    .testTarget(
        name: "TortoiseCoreTests",
        dependencies: ["TortoiseCore"]
    ),
    .testTarget(
        name: "TortoiseSVGTests",
        dependencies: [
            "TortoiseSVG",
            "TortoiseTestSupport",
            .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
        ]
    ),
    .testTarget(
        name: "TortoiseGCodeTests",
        dependencies: [
            "TortoiseGCode",
            "TortoiseTestSupport",
            .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
        ]
    ),
]

// TortoiseUI requires SwiftUI, which only exists on Apple platforms.
// This `#if` evaluates on the build host, so native Linux builds
// (e.g. the CI container) omit the UI product and targets entirely,
// letting plain `swift build` / `swift test` succeed there.
#if !os(Linux)
    products += [
        .library(name: "TortoiseUI", targets: ["TortoiseUI"]),
        .library(name: "ExamplesGallery", targets: ["ExamplesGallery"]),
        .executable(name: "ExamplesRunner", targets: ["ExamplesRunner"]),
    ]
    targets += [
        .target(
            name: "TortoiseUI",
            dependencies: ["TortoiseCore"]
        ),
        .testTarget(
            name: "TortoiseUITests",
            dependencies: [
                "TortoiseUI",
                "TortoiseTestSupport",
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        // Single-file example drawings with SwiftUI #Previews, plus a runner
        // (`swift run ExamplesRunner`) that regenerates docs/examples/*.svg.
        // This layout is load-bearing for Xcode previews (#31): the drawings must
        // be a library target (executable targets need ENABLE_DEBUG_DYLIB, which
        // SwiftPM cannot set), placed under Sources/, and both targets must be
        // exposed as products.
        .target(
            name: "ExamplesGallery",
            dependencies: ["TortoiseUI"],
            path: "Sources/Examples/Gallery",
        ),
        .executableTarget(
            name: "ExamplesRunner",
            dependencies: ["ExamplesGallery", "TortoiseSVG"],
            path: "Sources/Examples/Runner",
        ),
    ]
#endif

let package = Package(
    name: "TortoiseGraphics",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
        .visionOS(.v26),
    ],
    products: products,
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-docc-plugin", from: "1.4.0"),
        .package(url: "https://github.com/pointfreeco/swift-snapshot-testing", from: "1.19.6"),
    ],
    targets: targets
)
