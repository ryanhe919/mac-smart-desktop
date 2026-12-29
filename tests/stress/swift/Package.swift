// swift-tools-version: 6.0
// 定义 SmartDesktop 物理隔离的原生压力与稳定性测试 SwiftPM 包配置。
import PackageDescription

let package = Package(
    name: "SmartDesktopStress",
    platforms: [
        .macOS(.v14),
    ],
    dependencies: [
        .package(path: "../../../macos"),
    ],
    targets: [
        .testTarget(
            name: "SmartDesktopStressTests",
            dependencies: [
                .product(name: "SmartDesktopCore", package: "macos"),
                .product(name: "SmartDesktopCollectors", package: "macos"),
            ]
        ),
    ]
)
