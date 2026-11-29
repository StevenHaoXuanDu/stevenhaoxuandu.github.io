#if os(macOS)
import AppKit
import ETS2Core
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class AppModel: ObservableObject {
    // 检测结果
    @Published var appURL: URL?
    @Published var gameInfo = GameInfo()
    @Published var config: ConfigFile?
    @Published var status = OptimizationStatus()
    @Published var plan: OptimizationPlan?
    @Published var mods: ModScanResult?
    @Published var suggestions: [Suggestion] = []
    @Published var backupList: [BackupManifest] = []
    @Published var loadError: String?

    // 运行状态
    @Published var isGameRunning = false
    @Published var isSteamRunning = false
    @Published var busy = false

    // 选择
    @Published var profile: OptimizationProfile {
        didSet { UserDefaults.standard.set(profile.rawValue, forKey: "profile"); rebuildPlan() }
    }
    @Published var framePolicy: FramePolicy {
        didSet { UserDefaults.standard.set(framePolicy.rawValue, forKey: "framePolicy"); rebuildPlan() }
    }

    // 提示
    @Published var alert: AlertInfo?

    let paths = GamePaths()
    let optimizer: Optimizer
    let thermal: ThermalMonitor
    let modelIdentifier = sysctlString("hw.model") ?? "未知"
    let chipName = sysctlString("machdep.cpu.brand_string") ?? "未知"
    @Published var fanlessOverride: Bool? {
        didSet { UserDefaults.standard.set(fanlessOverride.map { $0 ? 1 : 0 } ?? -1, forKey: "fanless") }
    }
    var isFanless: Bool? { fanlessOverride ?? MacModel.isFanless(modelIdentifier: modelIdentifier) }

    struct AlertInfo: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        var offerQuitSteam = false
    }

    init() {
        optimizer = Optimizer(paths: paths)
        let d = UserDefaults.standard
        profile = OptimizationProfile(rawValue: d.string(forKey: "profile") ?? "") ?? .equivalent
        framePolicy = FramePolicy(rawValue: d.string(forKey: "framePolicy") ?? "") ?? .vsync
        let f = d.object(forKey: "fanless") as? Int ?? -1
        fanlessOverride = f < 0 ? nil : f == 1
        thermal = ThermalMonitor()
        thermal.onGameSessionEnded = { [weak self] hadThermalPressure in
            self?.gameSessionEnded(hadThermalPressure: hadThermalPressure)
        }
        thermal.onRunningStateChanged = { [weak self] game, steam in
            self?.isGameRunning = game
            self?.isSteamRunning = steam
        }
        refresh()
    }

    // MARK: 检测

    func refresh() {
        if let custom = UserDefaults.standard.string(forKey: "customGameAppPath"),
           FileManager.default.fileExists(atPath: custom) {
            appURL = URL(fileURLWithPath: custom)
        } else {
            appURL = paths.locateGameApp()
        }
        thermal.gameAppURL = appURL
        thermal.refreshRunningState()

        gameInfo = GameInspector.inspect(paths: paths, appURL: appURL)
        do {
            config = try optimizer.loadConfig()
            loadError = nil
        } catch {
            config = nil
            loadError = error.localizedDescription
        }
        status = optimizer.status(gameInfo: gameInfo)
        backupList = optimizer.backups.list()
        thermal.autoProtect = optimizer.loadState().autoThermalProtection
        rebuildPlan()

        let info = gameInfo, p = paths
        Task.detached(priority: .utility) {
            let result = ModScanner.scan(paths: p, gameInfo: info)
            await MainActor.run {
                self.mods = result
                self.rebuildSuggestions()
            }
        }
        rebuildSuggestions()
    }

    func rebuildPlan() {
        plan = config == nil ? nil : try? optimizer.plan(profile: profile, framePolicy: framePolicy)
    }

    func rebuildSuggestions() {
        suggestions = Advisor.suggestions(game: gameInfo, config: config, status: status, mods: mods, isFanless: isFanless)
    }

    // MARK: 一键优化

    func applyOptimization() {
        guard let plan else {
            alert = .init(title: "无法优化", message: loadError ?? "未找到 config.cfg。")
            return
        }
        thermal.refreshRunningState()
        if isGameRunning {
            alert = .init(title: "请先退出游戏", message: OptimizerError.gameRunning.localizedDescription)
            return
        }
        busy = true
        defer { busy = false }
        do {
            let report = try optimizer.apply(plan, gameRunning: isGameRunning, steamRunning: isSteamRunning)
            var msg = "已应用「\(plan.profile.name)」。\n修改了 \(report.changedKeys.count) 项配置"
            if report.launchOptionsWritten > 0 { msg += "，并为 \(report.launchOptionsWritten) 个 Steam 账号写入 -rdevice vk" }
            msg += "。\n优化前的文件已备份（\(report.backupID ?? "")）。"
            if !report.warnings.isEmpty { msg += "\n\n⚠️ " + report.warnings.joined(separator: "\n⚠️ ") }
            alert = .init(title: "优化完成", message: msg, offerQuitSteam: isSteamRunning && !report.warnings.isEmpty)
        } catch {
            alert = .init(title: "优化失败", message: error.localizedDescription)
        }
        refresh()
    }

    func restoreOriginal() {
        thermal.refreshRunningState()
        do {
            let keys = try optimizer.restoreOriginal(gameRunning: isGameRunning, steamRunning: isSteamRunning)
            alert = .init(title: "已还原", message: "已恢复 \(keys.count) 项为优化前的原值：\n\(keys.joined(separator: ", "))\n\n你在游戏中做的其他设置未被改动。")
        } catch OptimizerError.steamRunning {
            alert = .init(title: "请先退出 Steam", message: OptimizerError.steamRunning.localizedDescription, offerQuitSteam: true)
        } catch {
            alert = .init(title: "还原失败", message: error.localizedDescription)
        }
        refresh()
    }

    func restoreBackup(_ m: BackupManifest) {
        thermal.refreshRunningState()
        do {
            try optimizer.restoreBackup(m, gameRunning: isGameRunning, steamRunning: isSteamRunning)
            alert = .init(title: "已从备份恢复", message: "已将文件整体恢复到 \(m.created.formatted(date: .abbreviated, time: .standard)) 的状态。")
        } catch OptimizerError.steamRunning {
            alert = .init(title: "请先退出 Steam", message: OptimizerError.steamRunning.localizedDescription, offerQuitSteam: true)
        } catch {
            alert = .init(title: "恢复失败", message: error.localizedDescription)
        }
        refresh()
    }

    // MARK: 散热保护

    func setAutoThermal(_ on: Bool) {
        var s = optimizer.loadState()
        s.autoThermalProtection = on
        try? optimizer.saveState(s)
        thermal.autoProtect = on
    }

    /// 游戏退出后：若本次游戏中出现过热（serious/critical），自动切换到散热方案。
    private func gameSessionEnded(hadThermalPressure: Bool) {
        guard hadThermalPressure, thermal.autoProtect else { refresh(); return }
        var s = optimizer.loadState()
        s.thermalEventsLastSession += 1
        try? optimizer.saveState(s)
        guard s.appliedProfile != .thermal else { refresh(); return }
        // 等游戏把 config.cfg 写完再修改
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard let self else { return }
            self.thermal.refreshRunningState()
            guard !self.isGameRunning,
                  let plan = try? self.optimizer.plan(profile: .thermal, framePolicy: .vsync),
                  (try? self.optimizer.apply(plan, gameRunning: false, steamRunning: self.isSteamRunning)) != nil else {
                self.refresh(); return
            }
            self.profile = .thermal
            self.refresh()
            self.alert = .init(title: "已自动启用散热保护",
                               message: "刚才的游戏过程中 Mac 进入了较高的热压力状态（系统已降频）。已切换到「无风扇散热保护」方案，下次启动游戏生效。可随时切回其他方案。")
        }
    }

    // MARK: 动作

    func openGameFolder() {
        if let appURL {
            NSWorkspace.shared.activateFileViewerSelecting([appURL])
        } else {
            alert = .init(title: "未找到游戏", message: OptimizerError.gameNotFound.localizedDescription)
        }
    }

    func openUserDataFolder() {
        if FileManager.default.fileExists(atPath: paths.userData.path) {
            NSWorkspace.shared.open(paths.userData)
        } else {
            alert = .init(title: "未找到", message: OptimizerError.userDataNotFound(paths.userData.path).localizedDescription)
        }
    }

    func openBackupFolder() {
        try? FileManager.default.createDirectory(at: optimizer.backups.root, withIntermediateDirectories: true)
        NSWorkspace.shared.open(optimizer.backups.root)
    }

    func chooseGameLocation() {
        let panel = NSOpenPanel()
        panel.title = "选择 Euro Truck Simulator 2.app"
        panel.allowedContentTypes = [.application]
        panel.canChooseDirectories = false
        panel.directoryURL = paths.steamRoot.appendingPathComponent("steamapps/common")
        if panel.runModal() == .OK, let url = panel.url {
            UserDefaults.standard.set(url.path, forKey: "customGameAppPath")
            refresh()
        }
    }

    func launchWithVulkan() {
        if let url = SteamLaunchOptions.launchURL() { NSWorkspace.shared.open(url) }
    }

    func quitSteam() {
        NSRunningApplication.runningApplications(withBundleIdentifier: ThermalMonitor.steamBundleID).forEach { $0.terminate() }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            self?.thermal.refreshRunningState()
        }
    }
}

func sysctlString(_ name: String) -> String? {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
    var buf = [CChar](repeating: 0, count: size)
    guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
    return String(cString: buf)
}
#endif
