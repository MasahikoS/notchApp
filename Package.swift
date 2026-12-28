// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MacNoPocket",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "MacNoPocketCore",
            targets: ["MacNoPocketCore"]
        ),
        .library(
            name: "MacNoPocketProductivity",
            targets: ["MacNoPocketProductivity"]
        ),
        .executable(
            name: "MacNoPocket",
            targets: ["MacNoPocket"]
        )
    ],
    targets: [
        .target(
            name: "MacNoPocketCore",
            path: "Sources/MacNoPocketCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("CoreGraphics")
            ]
        ),
        .target(
            name: "MacNoPocketProductivity",
            dependencies: ["MacNoPocketCore"],
            path: "Sources/MacNoPocketProductivity",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("QuickLook"),
                .linkedFramework("QuickLookThumbnailing"),
                .linkedFramework("Vision"),
                .linkedFramework("CoreML"),
                .linkedFramework("Metal"),
                .linkedFramework("PDFKit"),
                .linkedFramework("ImageIO"),
                .linkedFramework("CoreGraphics")
            ]
        ),
        .executableTarget(
            name: "MacNoPocket",
            dependencies: ["MacNoPocketCore", "MacNoPocketProductivity"],
            path: "Sources/MacNoPocket",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .executableTarget(
            name: "MacNoPocketCoreCheck",
            dependencies: ["MacNoPocketCore"],
            path: "Sources/MacNoPocketCoreCheck"
        ),
        .executableTarget(
            name: "MacNoPocketProductivityCheck",
            dependencies: ["MacNoPocketCore", "MacNoPocketProductivity"],
            path: "Sources/MacNoPocketProductivityCheck",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("PDFKit"),
                .linkedFramework("ImageIO"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreML"),
                .linkedFramework("Metal"),
                .linkedFramework("Vision")
            ]
        ),
        .executableTarget(
            name: "MacNoPocketPreviewRenderer",
            dependencies: ["MacNoPocketCore", "MacNoPocketProductivity"],
            path: "Sources/MacNoPocketPreviewRenderer",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreImage"),
                .linkedFramework("SwiftUI")
            ]
        )
    ]
)
