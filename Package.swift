// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "IZZVideo",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "IZZVideoCore", targets: ["IZZVideoCore"]),
        .executable(name: "IZZVideo", targets: ["IZZVideo"])
    ],
    targets: [
        .target(
            name: "IZZVideoCore",
            path: "Sources/IZZVideoCore"
        ),
        .executableTarget(
            name: "IZZVideo",
            dependencies: ["IZZVideoCore"],
            path: "Sources/IZZVideo",
            exclude: ["Resources"]
        ),
        .testTarget(
            name: "IZZVideoTests",
            dependencies: ["IZZVideoCore"],
            path: "Tests/IZZVideoTests"
        )
    ]
)
