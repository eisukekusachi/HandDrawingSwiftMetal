// swift-tools-version: 6.1
//
// Feature — presentation layer: screens, view models, UI state, and app domain
// wired to Core and *View packages.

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
        .package(path: "../CanvasView"),
        .package(path: "../FileView"),
        .package(path: "../TextureLayerView"),
        .package(path: "../PaletteView"),
        .package(path: "../PaletteEditView"),
        .package(path: "../PopupView"),
    ],
    targets: [
        .target(
            name: "Feature",
            dependencies: [
                "Core",
                "CanvasView",
                "FileView",
                "TextureLayerView",
                "PaletteView",
                "PaletteEditView",
                "PopupView",
            ],
            path: "Sources",
            resources: [
                .process("Resources"),
                .process("Views/HandDrawingView/HandDrawingViewController.xib"),
                .process("Views/HandDrawingView/HandDrawingContentView.xib"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
    ]
)