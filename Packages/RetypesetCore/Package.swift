// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "RetypesetCore",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "RetypesetCore",
            targets: ["RetypesetCore"]
        )
    ],
    targets: [
        .target(
            name: "RetypesetCore",
            linkerSettings: [
                .linkedFramework("PDFKit"),
                .linkedFramework("Vision"),
                .linkedFramework("CoreImage"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreText"),
                .linkedFramework("Security")
            ]
        ),
        .testTarget(
            name: "RetypesetCoreTests",
            dependencies: ["RetypesetCore"]
        )
    ]
)
