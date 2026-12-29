// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FanDeck",
    platforms: [
        .macOS("26.0")
    ],
    products: [
        .library(name: "FanDeckShared", targets: ["FanDeckShared"]),
        .executable(name: "FanDeck", targets: ["FanDeck"]),
        .executable(name: "FanDeckHelper", targets: ["FanDeckHelper"]),
        .executable(name: "FanDeckControl", targets: ["FanDeckControl"]),
        .executable(name: "FanDeckCtl", targets: ["FanDeckCtl"])
    ],
    targets: [
        .target(
            name: "FanDeckAuth",
            path: "Sources/FanDeckAuth",
            publicHeadersPath: "include",
            linkerSettings: [.linkedFramework("Security")]
        ),
        .target(
            name: "FanDeckShared",
            path: "Sources/FanDeckShared",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "FanDeckHelper",
            dependencies: ["FanDeckShared"],
            path: "Sources/FanDeckHelper",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "FanDeck",
            dependencies: ["FanDeckShared", "FanDeckAuth"],
            path: "Sources/FanDeck",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "FanDeckControl",
            dependencies: ["FanDeckShared"],
            path: "Sources/FanDeckControl",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "FanDeckCtl",
            dependencies: ["FanDeckShared"],
            path: "Sources/FanDeckCtl",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
