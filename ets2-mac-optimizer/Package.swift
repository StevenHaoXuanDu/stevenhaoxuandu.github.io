// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ETS2MacOptimizer",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "ETS2Optimizer", targets: ["ETS2Optimizer"]),
        .library(name: "ETS2Core", targets: ["ETS2Core"]),
    ],
    targets: [
        // 纯 Foundation 的核心逻辑：配置解析、Steam 启动项、备份、模组扫描。
        // 不依赖 AppKit，便于单元测试。
        .target(name: "ETS2Core"),
        // SwiftUI 图形界面（仅 macOS）。
        .executableTarget(
            name: "ETS2Optimizer",
            dependencies: ["ETS2Core"]
        ),
        .testTarget(
            name: "ETS2CoreTests",
            dependencies: ["ETS2Core"]
        ),
    ]
)
