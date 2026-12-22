// swift-tools-version: 6.0
import PackageDescription

/// Everything except the SwiftUI screens: money maths, dates, data models,
/// validation and the SQLite database. Kept in a package so it builds and
/// tests on its own (`swift test`) and the app target stays thin.
let package = Package(
    name: "ClearCentsKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "ClearCentsKit", targets: ["ClearCentsKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
    ],
    targets: [
        .target(
            name: "ClearCentsKit",
            dependencies: [.product(name: "GRDB", package: "GRDB.swift")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "ClearCentsKitTests",
            dependencies: ["ClearCentsKit", .product(name: "GRDB", package: "GRDB.swift")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
