// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "WinMode",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "WinMode", targets: ["WinMode"])
    ],
    targets: [
        // Pure, side-effect-free logic. Fully unit tested.
        .target(name: "WinModeCore"),
        // AppKit / Accessibility / ScreenCaptureKit glue.
        .executableTarget(
            name: "WinMode",
            dependencies: ["WinModeCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(name: "WinModeTests", dependencies: ["WinModeCore"])
    ]
)
