// swift-tools-version: 6.3
// 定义 SmartDesktop macOS 原生工程的 SwiftPM 模块依赖与编译目标配置。
import PackageDescription

let package = Package(
    name: "SmartDesktop",
    platforms: [
        .macOS(.v15),
    ],
    products: [
        .executable(
            name: "SmartDesktop",
            targets: ["SmartDesktopApp"]
        ),
        .library(
            name: "SmartDesktopCore",
            targets: ["SmartDesktopCore"]
        ),
        .library(
            name: "SmartDesktopLLM",
            targets: ["SmartDesktopLLM"]
        ),
        .library(
            name: "SmartDesktopCollectors",
            targets: ["SmartDesktopCollectors"]
        ),
        .library(
            name: "SmartDesktopActions",
            targets: ["SmartDesktopActions"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftwasm/WasmKit.git", from: "0.5.1"),
    ],
    targets: [
        .target(
            name: "SmartDesktopCore",
            dependencies: []
        ),
        .target(
            name: "SmartDesktopLLM",
            dependencies: ["SmartDesktopCore"]
        ),
        .target(
            name: "SmartDesktopCollectors",
            dependencies: [
                "SmartDesktopCore",
                .product(name: "WasmKit", package: "WasmKit"),
                .product(name: "WasmKitWASI", package: "WasmKit"),
            ]
        ),
        .target(
            name: "SmartDesktopActions",
            dependencies: ["SmartDesktopCore"]
        ),
        .executableTarget(
            name: "SmartDesktopApp",
            dependencies: [
                "SmartDesktopCore",
                "SmartDesktopLLM",
                "SmartDesktopCollectors",
                "SmartDesktopActions",
            ],
            exclude: [
                "Resources/Info.plist",
                "Resources/AppIcon.icns",
                "Resources/AppIcon.png",
            ],
            linkerSettings: [
                .linkedFramework("Carbon"),
            ]
        ),
        .testTarget(
            name: "SmartDesktopCoreTests",
            dependencies: ["SmartDesktopCore"]
        ),
        .testTarget(
            name: "SmartDesktopLLMTests",
            dependencies: [
                "SmartDesktopCore",
                "SmartDesktopLLM",
            ]
        ),
        .testTarget(
            name: "SmartDesktopCollectorsTests",
            dependencies: [
                "SmartDesktopCore",
                "SmartDesktopCollectors",
            ]
        ),
        .testTarget(
            name: "SmartDesktopActionsTests",
            dependencies: [
                "SmartDesktopCore",
                "SmartDesktopActions",
            ]
        ),
        .testTarget(
            name: "SmartDesktopAppUITests",
            dependencies: [
                "SmartDesktopCore",
                "SmartDesktopApp",
            ]
        ),
    ]
)
