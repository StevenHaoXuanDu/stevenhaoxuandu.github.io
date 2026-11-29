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
                Button("重新检测") { model.refresh() }.keyboardShortcut("r")
                Button("打开游戏文件夹") { model.openGameFolder() }
                Button("打开用户数据文件夹") { model.openUserDataFolder() }
                Divider()
                Button("以 Vulkan 启动游戏") { model.launchWithVulkan() }
            }
        }
    }
}
#endif
