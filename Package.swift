// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PadBridge",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "PadBridge", targets: ["PadBridgeApp"])
    ],
    targets: [
        .target(
            name: "CUSBXInput",
            path: "Sources/CUSBXInput",
            publicHeadersPath: "include",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreFoundation")
            ]
        ),
        .executableTarget(
            name: "PadBridgeApp",
            dependencies: ["CUSBXInput"],
            path: "Sources/PadBridgeApp",
            linkerSettings: [
                .linkedFramework("GameController"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        )
    ]
)
