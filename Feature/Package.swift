// swift-tools-version: 6.1
//
// Feature — presentation layer for HandDrawing. Depends on Core for foundation.
// View packages and UI code will live here as the migration proceeds.

import PackageDescription

let package = Package(
    name: "Feature",
    platforms: [
        .iOS(.v15)
    ],
    products: [
        .library(
            name: "Feature",
            targets: ["Feature"]
        ),
    ],
    dependencies: [
        .package(path: "../Core"),
    ],
    targets: [
        .target(
            name: "Feature",
            dependencies: ["Core"],
            path: "Sources",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
    ]
)
