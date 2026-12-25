// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "scinfu-SwiftSoup",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "SwiftSoup", targets: ["SwiftSoup"]),
        .executable(name: "SwiftSoupProfile", targets: ["SwiftSoupProfile"]),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/whatwg-dom", branch: "main", traits: ["Forest"]),
        .package(url: "https://github.com/rule-codes/whatwg-html", branch: "main", traits: ["Tree"]),
    ],
    targets: [
        .target(
            name: "SwiftSoupAdapter",
            dependencies: [
                .product(name: "WHATWG DOM", package: "whatwg-dom"),
                .product(name: "WHATWG DOM Forest", package: "whatwg-dom"),
                .product(name: "WHATWG HTML", package: "whatwg-html"),
                .product(name: "WHATWG HTML Named Character References", package: "whatwg-html"),
                .product(name: "WHATWG HTML Tokenizer", package: "whatwg-html"),
                .product(name: "WHATWG HTML Tree", package: "whatwg-html"),
            ],
            path: "Adapter",
            swiftSettings: [.enableExperimentalFeature("CheckImplementationOnly")]
        ),
        .target(
            name: "SwiftSoup",
            dependencies: [
                .target(name: "SwiftSoupAdapter")
            ],
            path: "Sources"
        ),
        .executableTarget(
            name: "SwiftSoupProfile",
            dependencies: [
                .target(name: "SwiftSoup")
            ],
            path: "Tools/SwiftSoupProfile"
        ),
        .testTarget(
            name: "SwiftSoupTests",
            dependencies: [
                .target(name: "SwiftSoup")
            ]
        ),
        .testTarget(
            name: "SwiftSoupAdapter Tests",
            dependencies: [
                .target(name: "SwiftSoupAdapter")
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro, .test].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
