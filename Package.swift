// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Sukun",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(
            name: "SukunCore",
            targets: ["SukunCore"]
        ),
        .executable(
            name: "Sukun",
            targets: ["Sukun"]
        )
    ],
    targets: [
        .target(
            name: "SukunCore",
            path: "Sources/SukunCore",
            resources: [
                .copy("Resources")
            ]
        ),
        .executableTarget(
            name: "Sukun",
            dependencies: ["SukunCore"],
            path: "Sources/Sukun",
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Info.plist"
                ])
            ]
        ),
        .testTarget(
            name: "SukunTests",
            dependencies: ["SukunCore"],
            path: "Tests/SukunTests"
        )
    ]
)
