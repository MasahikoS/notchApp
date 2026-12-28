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
        .executableTarget(
            name: "MacNoPocket",
            dependencies: ["MacNoPocketCore"],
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
            name: "MacNoPocketPreviewRenderer",
            dependencies: ["MacNoPocketCore"],
            path: "Sources/MacNoPocketPreviewRenderer",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreImage"),
                .linkedFramework("SwiftUI")
            ]
        )
    ]
)
