// swift-tools-version:5.9
// Upwatch iOS SDK 0.4.0 as a binary. Written by upwatch-ios/Scripts/publish-dist.sh.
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
            url: "https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/ios/0.4.0/Upwatch.xcframework.zip",
            checksum: "8857c9684038a6b04203fcfa8aada4de345874f3a8948cdc439c9954217bd55c"
        ),
    ]
)
