// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "RippleEdit",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "RippleEdit",
            targets: ["RippleEdit"]
        )
    ],
    targets: [
        .executableTarget(
            name: "RippleEdit"
        )
    ]
)
