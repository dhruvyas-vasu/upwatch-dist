// swift-tools-version:5.9
// Upwatch iOS SDK 0.5.0 as a binary. Written by upwatch-ios/Scripts/publish-dist.sh.
import PackageDescription

let package = Package(
    name: "Upwatch",
    platforms: [.iOS(.v13)],
    products: [
        .library(name: "Upwatch", targets: ["Upwatch"]),
    ],
    targets: [
        .binaryTarget(
            name: "Upwatch",
            url: "https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/ios/0.5.0/Upwatch.xcframework.zip",
            checksum: "c31f75905101bf6e9aabc4c3d34c333e8c36e043a78d17882df34d1a4ae48611"
        ),
    ]
)
