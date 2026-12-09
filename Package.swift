// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DeskVeil",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "DeskVeil", targets: ["DeskVeil"]),
        .executable(name: "deskveil-status", targets: ["DeskVeilStatus"])
    ],
    targets: [
        .target(
            name: "DeskVeilShared",
            path: "Sources/DeskVeilShared"
        ),
        .executableTarget(
            name: "DeskVeilStatus",
            dependencies: ["DeskVeilShared"],
            path: "Sources/DeskVeilStatus"
        ),
        .executableTarget(
            name: "DeskVeil",
            dependencies: ["DeskVeilShared"],
            path: "Sources/DeskVeil",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("IOKit"),
                .linkedFramework("CryptoKit"),
                .linkedFramework("LocalAuthentication"),
                .linkedFramework("LocalAuthenticationEmbeddedUI"),
                .linkedFramework("ServiceManagement"),
                .linkedLibrary("sqlite3")
            ]
        )
    ]
)
