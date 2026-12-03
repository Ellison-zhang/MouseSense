// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MouseSense",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "MouseSenseCore", targets: ["MouseSenseCore"]),
        .executable(name: "MouseSense", targets: ["MouseSense"])
    ],
    targets: [
        .target(
            name: "CIOKitHID",
            publicHeadersPath: "include",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreFoundation")
            ]
        ),
        .target(
            name: "MouseSenseCore",
            dependencies: ["CIOKitHID"],
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices")
            ]
        ),
        .executableTarget(
            name: "MouseSense",
            dependencies: ["MouseSenseCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .testTarget(
            name: "MouseSenseCoreTests",
            dependencies: ["MouseSenseCore"]
        )
    ]
)
