#if os(macOS)
import SwiftUI

@main
struct ETS2OptimizerApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("ETS2 本体优化器") {
            ContentView()
                .environmentObject(model)
                .environmentObject(model.thermal)
                .frame(minWidth: 980, minHeight: 680)
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("游戏") {
                Group {
                    Button("重新检测") { model.refresh() }.keyboardShortcut("r")
                    Button("打开游戏文件夹") { model.openGameFolder() }
                    Button("打开用户数据文件夹") { model.openUserDataFolder() }
                }
                Divider()
                Group {
                    Button("以 Vulkan 启动游戏") { model.launchWithVulkan() }
                    Button("重启 Steam 并以 Vulkan 启动") { model.restartSteamAndLaunch() }
                }
                Divider()
                Group {
                    Button("Vulkan 抓拍游戏画面（⌃⌥P）") { model.captureGameWindow() }
                    Button("打开截图文件夹") { model.openScreenshotFolder() }
                }
                Divider()
                Button(model.benchmarkOn ? "关闭性能 HUD" : "性能测试（Metal HUD）") {
                    if model.benchmarkOn { model.stopBenchmark() } else { model.startBenchmark() }
                }
            }
        }
    }
}
#endif
