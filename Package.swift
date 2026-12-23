// swift-tools-version:5.9
// Upwatch iOS SDK 0.4.2 as a binary. Written by upwatch-ios/Scripts/publish-dist.sh.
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
            url: "https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/ios/0.4.2/Upwatch.xcframework.zip",
            checksum: "169ff0e2b9798a78e5f60417375892cca9f76f0f21ef7723b2efc12c8c9be7a1"
        ),
    ]
)
