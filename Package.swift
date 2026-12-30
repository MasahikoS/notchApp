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
        .library(
            name: "MacNoPocketLiveSystem",
            targets: ["MacNoPocketLiveSystem"]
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
        .target(
            name: "MacNoPocketLiveSystem",
            dependencies: ["MacNoPocketCore"],
            path: "Sources/MacNoPocketLiveSystem",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("EventKit"),
                .linkedFramework("Speech"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("IOKit"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .executableTarget(
            name: "MacNoPocket",
            dependencies: ["MacNoPocketCore", "MacNoPocketProductivity", "MacNoPocketLiveSystem"],
            path: "Sources/MacNoPocket",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("ServiceManagement")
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
            name: "MacNoPocketLiveSystemCheck",
            dependencies: ["MacNoPocketCore", "MacNoPocketLiveSystem"],
            path: "Sources/MacNoPocketLiveSystemCheck",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("IOKit")
            ]
        ),
        .executableTarget(
            name: "MacNoPocketPreviewRenderer",
            dependencies: ["MacNoPocketCore", "MacNoPocketProductivity", "MacNoPocketLiveSystem"],
            path: "Sources/MacNoPocketPreviewRenderer",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreImage"),
                .linkedFramework("SwiftUI")
            ]
        )
    ]
)
