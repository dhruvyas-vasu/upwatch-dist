// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "upwatch_flutter",
    platforms: [
        .iOS("15.0")
    ],
    products: [
        .library(name: "upwatch-flutter", targets: ["upwatch_flutter"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        // The Upwatch iOS SDK as a binary (closed source). Not in git: tool/build_native_sdks.sh
        // builds it from upwatch-ios into Frameworks/.
        .binaryTarget(name: "Upwatch", path: "Frameworks/Upwatch.xcframework"),
        .target(
            name: "upwatch_flutter",
            dependencies: [
                "Upwatch",
                .product(name: "FlutterFramework", package: "FlutterFramework"),
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        ),
    ]
)
