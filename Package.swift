// swift-tools-version:5.9
// Upwatch iOS SDK 0.4.1 as a binary. Written by upwatch-ios/Scripts/publish-dist.sh.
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
            url: "https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/ios/0.4.1/Upwatch.xcframework.zip",
            checksum: "a39d7021b5610c0afbfdcaf86aa6afa25b1f450d3ed4789bbe8eae21506331c1"
        ),
    ]
)
