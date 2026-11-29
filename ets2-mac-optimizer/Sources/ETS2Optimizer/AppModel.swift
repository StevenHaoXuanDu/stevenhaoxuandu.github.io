#if os(macOS)
import AppKit
import ETS2Core
import IOKit.ps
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
    @Published var system = SystemConditions()
    /// 游戏运行时，从进程参数中读取到的实际启动参数与环境变量
    @Published var live: LiveVerification?
    @Published var benchmarkOn = false

    // 照片修复
    @Published var photos: [PhotoRecord] = []
    @Published var photoAutoRepair: Bool { didSet { UserDefaults.standard.set(photoAutoRepair, forKey: "photoAutoRepair") } }
    @Published var hotKeyEnabled: Bool { didSet { UserDefaults.standard.set(hotKeyEnabled, forKey: "hotKey"); configureHotKey() } }
    @Published var hotKeyActive = false
    @Published var lastCapture: URL?
    @Published var blackPhotosThisSession = 0
    // 后台资源
    @Published var resources: ResourceSnapshot?
    @Published var resourcesLoading = false
    @Published var displayPixels: [Int]?
    @Published var displayMaxRefresh: Int?

    // 引擎底层：MoltenVK / 日志 / 磁盘
    @Published var moltenVKBinary: URL?
    @Published var bundledMVKVersion: String?
    @Published var codeSign: CodeSignInfo?
    @Published var mvkSwap: MoltenVKSwapRecord?
    @Published var logDiagnosis: LogDiagnosis?
    @Published var installOnExternal = false
    @Published var freeDiskBytes: Int64?
    lazy var swapper = MoltenVKSwapper(toolData: paths.toolData, run: { AppModel.runAll($0, $1) })

    // 崩溃分析
    @Published var lastCrash: CrashDiagnosis?
    var crashReportsDir: URL { paths.home.appendingPathComponent("Library/Logs/DiagnosticReports", isDirectory: true) }

    // 底层运行环境
    @Published var steamArch: BinaryArch = .unknown
    @Published var runningArch: RuntimeArch?
    @Published var gameModeTool: String?
    @Published var gameModeForced = false
    let isAppleSilicon = sysctlInt("hw.optional.arm64") == 1
    private var hotKey: GlobalHotKey?
    private var lastPhotoScan = Date()
    private var analyzedPaths: Set<String> = []

    // 运行状态
    @Published var isGameRunning = false
    @Published var isSteamRunning = false
    @Published var busy = false
    @Published var busyMessage = ""

    // 选择
    @Published var profile: OptimizationProfile {
        didSet { UserDefaults.standard.set(profile.rawValue, forKey: "profile"); rebuildPlan() }
    }
    @Published var options: OptimizationOptions {
        didSet {
            if let data = try? JSONEncoder().encode(options) { UserDefaults.standard.set(data, forKey: "options") }
            rebuildPlan()
        }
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

    private var liveTimer: Timer?

    struct AlertInfo: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        var offerQuitSteam = false
        var offerRestartSteam = false
        var crashFix: CrashDiagnosis?
    }

    init() {
        optimizer = Optimizer(paths: paths)
        let d = UserDefaults.standard
        profile = OptimizationProfile(rawValue: d.string(forKey: "profile") ?? "") ?? .equivalent
        options = d.data(forKey: "options").flatMap { try? JSONDecoder().decode(OptimizationOptions.self, from: $0) } ?? OptimizationOptions()
        photoAutoRepair = d.object(forKey: "photoAutoRepair") as? Bool ?? true
        hotKeyEnabled = d.object(forKey: "hotKey") as? Bool ?? true
        let f = d.object(forKey: "fanless") as? Int ?? -1
        fanlessOverride = f < 0 ? nil : f == 1
        thermal = ThermalMonitor()
        thermal.onGameSessionEnded = { [weak self] hadThermalPressure in
            self?.gameSessionEnded(hadThermalPressure: hadThermalPressure)
        }
        thermal.onRunningStateChanged = { [weak self] game, steam in
            guard let self else { return }
            self.isGameRunning = game
            self.isSteamRunning = steam
            self.updateLiveVerification()
        }
        // 游戏运行时每 10 秒验证一次进程参数；同时刷新电源状态
        liveTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                self.updateSystemConditions()
                self.updateLiveVerification()
                if self.isGameRunning { self.scanNewPhotos() }
            }
        }
        _ = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in self.updateSystemConditions() }
        }
        configureHotKey()
        refresh()
        loadPhotos()
        refreshResources()
        healEnvironment()
        checkCrashes(announce: true)
    }

    // MARK: 崩溃分析与自愈

    /// 清除旧版本默认注入、现已确认会导致崩溃的 MoltenVK 参数（异步队列提交等）。
    func healEnvironment() {
        guard let removed = try? optimizer.reconcileEnvironment(options: options), !removed.isEmpty else { return }
        refresh()
        alert = .init(title: "已修复导致游戏崩溃的设置",
                      message: "旧版本默认开启的“异步队列提交”会让 ETS2 在启动或切换全屏时崩溃（崩溃线程 MoltenVKQueue…Dispatch）。已移除：\n\(removed.joined(separator: "\n"))\n\n正在运行的 Steam 仍保留旧设置，需要重启 Steam 才生效。",
                      offerRestartSteam: isSteamRunning)
    }

    /// 读取最新的游戏崩溃报告并诊断。announce 为 true 时，若有本次未提示过的新崩溃则弹出修复提示。
    func checkCrashes(announce: Bool) {
        let files = CrashAnalyzer.reportFiles(in: crashReportsDir)
        guard let latest = files.first,
              let text = try? String(contentsOf: latest, encoding: .utf8),
              let report = CrashAnalyzer.parse(text, file: latest) else {
            lastCrash = nil
            return
        }
        let state = optimizer.loadState()
        let diag = CrashAnalyzer.diagnose(report, moltenVKReplaced: swapper.isSwapped(),
                                          asyncSubmitInjected: state.installedEnv["MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS"] == "0",
                                          experimentalOn: options.moltenVKExperimental,
                                          gameHasARM64: gameInfo.arch == .universal || gameInfo.arch == .arm64)
        lastCrash = diag
        let seenKey = "lastAnnouncedCrash"
        guard announce, UserDefaults.standard.string(forKey: seenKey) != latest.lastPathComponent else { return }
        UserDefaults.standard.set(latest.lastPathComponent, forKey: seenKey)
        // 只提示最近 3 天内的崩溃
        let modified = (try? latest.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        guard Date().timeIntervalSince(modified) < 3 * 86400 else { return }
        alert = .init(title: diag.title,
                      message: diag.detail + (diag.actions.isEmpty ? "" : "\n\n一键修复将：" + diag.actions.map(\.label).joined(separator: "、") + "。"),
                      crashFix: diag.actions.isEmpty ? nil : diag)
    }

    /// 执行诊断给出的修复动作。
    func applyCrashFix(_ d: CrashDiagnosis) {
        var notes: [String] = []
        for a in d.actions {
            switch a {
            case .disableAsyncSubmit, .disableExperimentalMVK:
                if options.moltenVKExperimental { options.moltenVKExperimental = false }
                _ = try? optimizer.reconcileEnvironment(options: options)
                // 防止旧会话残留
                optimizer.injector.unset("MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS")
                notes.append(a.label)
            case .disableHUD:
                stopBenchmark()
                optimizer.injector.unset(MoltenVKTuning.hud.key)
                notes.append(a.label)
            case .restoreMoltenVK:
                if swapper.isSwapped(), (try? swapper.restore()) != nil { notes.append(a.label) }
            case .restartSteam, .launchNative:
                break
            }
        }
        refresh()
        if d.actions.contains(.launchNative) {
            restartSteam(launchGame: false) { [weak self] in self?.launchNativeDirect() }
        } else if d.actions.contains(.restartSteam) {
            restartSteam(launchGame: true)
        }
        alert = .init(title: "已执行修复", message: (notes.isEmpty ? "无需修改设置。" : notes.joined(separator: "\n")) + "\n\n正在重启 Steam 并启动游戏。如果仍然崩溃，请把新的崩溃报告发来。")
    }

    func openCrashReportsFolder() {
        NSWorkspace.shared.open(crashReportsDir)
    }

    // MARK: 引擎底层

    /// 读取命令的标准输出与标准错误（codesign -d 把信息写到 stderr）。
    nonisolated static func runAll(_ exe: String, _ args: [String]) -> (Int32, String) {
        guard FileManager.default.isExecutableFile(atPath: exe) else { return (127, "") }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return (126, "") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }

    /// .dylib 直接返回；.framework 解析到其中真正的二进制。
    static func resolveMoltenVKBinary(_ url: URL?) -> URL? {
        guard let url else { return nil }
        if url.pathExtension == "framework" {
            let name = url.deletingPathExtension().lastPathComponent
            let bin = url.appendingPathComponent(name).resolvingSymlinksInPath()
            return FileManager.default.fileExists(atPath: bin.path) ? bin : nil
        }
        return url.resolvingSymlinksInPath()
    }

    func refreshEngineInfo() {
        swapper.reconcile()
        mvkSwap = swapper.record()
        moltenVKBinary = Self.resolveMoltenVKBinary(gameInfo.bundledMoltenVK ?? GameInspector.inspect(paths: paths, appURL: appURL).bundledMoltenVK)
        bundledMVKVersion = moltenVKBinary.flatMap(MachO.dylibVersion)
        if let appURL {
            let d = Self.runAll("/usr/bin/codesign", ["-dv", "--verbose=2", appURL.path]).1
            let e = Self.runAll("/usr/bin/codesign", ["-d", "--entitlements", "-", "--xml", appURL.path]).1
            codeSign = CodeSignInfo.parse(details: d, entitlements: e)
            let v = try? appURL.resourceValues(forKeys: [.volumeIsInternalKey, .volumeIsLocalKey])
            installOnExternal = v?.volumeIsInternal == false || v?.volumeIsLocal == false
        }
        let home = FileManager.default.homeDirectoryForCurrentUser
        freeDiskBytes = (try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage

        let logURL = paths.gameLog
        Task.detached(priority: .utility) {
            guard let h = try? FileHandle(forReadingFrom: logURL) else { return }
            defer { try? h.close() }
            let size = (try? h.seekToEnd()) ?? 0
            // 只分析最后 16 MB
            let start = size > 16 * 1024 * 1024 ? size - 16 * 1024 * 1024 : 0
            try? h.seek(toOffset: start)
            let data = h.readDataToEndOfFile()
            let text = String(decoding: data, as: UTF8.self)
            let diag = LogAnalyzer.analyze(text, sizeBytes: size)
            await MainActor.run {
                self.logDiagnosis = diag
                self.updateSystemConditions()
                self.rebuildSuggestions()
            }
        }
    }

    /// 选择官方新版 libMoltenVK.dylib 替换游戏自带的版本。
    func chooseMoltenVKUpgrade() {
        guard !isGameRunning else {
            alert = .init(title: "请先退出游戏", message: OptimizerError.gameRunning.localizedDescription)
            return
        }
        guard let target = moltenVKBinary, let sign = codeSign else {
            alert = .init(title: "无法升级", message: "没有在游戏包内找到 MoltenVK，这个游戏版本可能没有 Vulkan 渲染器。")
            return
        }
        let panel = NSOpenPanel()
        panel.title = "选择新版 libMoltenVK.dylib（来自 KhronosGroup/MoltenVK 官方发布包）"
        panel.allowedContentTypes = [UTType(filenameExtension: "dylib") ?? .data]
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let cand = panel.url else { return }

        installMoltenVK(candidate: cand, target: target, sign: sign, askConfirm: true)
    }

    /// 校验并替换。askConfirm=false 用于自动升级（用户已在发起前确认）。
    func installMoltenVK(candidate cand: URL, target: URL, sign: CodeSignInfo, askConfirm: Bool) {
        let candVersion = MachO.dylibVersion(at: cand)
        let issues = MoltenVKUpgrade.validate(candidate: cand, candidateArch: GameInspector.machOArch(at: cand),
                                              candidateVersion: candVersion,
                                              bundledVersion: mvkSwap?.installedVersion ?? bundledMVKVersion,
                                              gameArch: gameInfo.arch, sign: sign)
        if let blocking = issues.first(where: \.blocking) {
            alert = .init(title: "不能替换", message: blocking.message)
            return
        }
        if issues.contains(where: { if case .notNewer = $0 { return true } else { return false } }) && !askConfirm {
            alert = .init(title: "已是最新", message: "游戏当前使用的 MoltenVK 不比官方最新版旧，无需升级。")
            return
        }
        if askConfirm {
            let confirm = NSAlert()
            confirm.messageText = "把游戏的 MoltenVK 从 \(bundledMVKVersion ?? "未知") 换成 \(candVersion ?? "未知")？"
            confirm.informativeText = (issues.map(\.message) + [
                "原版会先备份，在本页或“还原”中可以一键换回。",
                "游戏更新或在 Steam 中“验证游戏文件完整性”都会把它换回原版。本工具会检测到，届时重新替换即可。",
                "替换后如果出现黑屏、闪退或画面错误，请立即还原。",
            ]).joined(separator: "\n\n")
            confirm.addButton(withTitle: "替换")
            confirm.addButton(withTitle: "取消")
            guard confirm.runModal() == .alertFirstButtonReturn else { return }
        }
        do {
            try swapper.install(candidate: cand, over: target, originalVersion: bundledMVKVersion, newVersion: candVersion)
            alert = .init(title: "已升级 MoltenVK", message: "游戏现在使用 MoltenVK \(candVersion ?? "")。启动游戏后，请在“运行中验证”和画面中确认一切正常。")
        } catch {
            alert = .init(title: "替换失败", message: error.localizedDescription)
        }
        refresh()
    }

    /// 一键自动升级：从 GitHub 获取 KhronosGroup/MoltenVK 最新正式版 → 下载 macOS 包 → 解压 → 校验 → 替换。
    func autoUpgradeMoltenVK() {
        guard !isGameRunning else {
            alert = .init(title: "请先退出游戏", message: OptimizerError.gameRunning.localizedDescription)
            return
        }
        guard let target = moltenVKBinary, let sign = codeSign else {
            alert = .init(title: "无法升级", message: "没有在游戏包内找到 MoltenVK，这个游戏版本可能没有 Vulkan 渲染器。")
            return
        }
        guard sign.allowsReplacingLibraries else {
            alert = .init(title: "不能替换", message: MoltenVKUpgradeIssue.libraryValidation.message)
            return
        }
        let confirm = NSAlert()
        confirm.messageText = "自动下载并安装最新版 MoltenVK？"
        confirm.informativeText = "将从 github.com/KhronosGroup/MoltenVK 下载官方最新正式版，校验架构、版本和签名限制后替换游戏自带的 \(bundledMVKVersion ?? "")。原版会先备份，可以一键换回。游戏更新后会恢复为原版。"
        confirm.addButton(withTitle: "下载并安装")
        confirm.addButton(withTitle: "取消")
        guard confirm.runModal() == .alertFirstButtonReturn else { return }

        busy = true
        busyMessage = "正在获取 MoltenVK 最新版本…"
        Task { @MainActor in
            defer { self.busy = false; self.busyMessage = "" }
            do {
                var req = URLRequest(url: MoltenVKRelease.latestAPI)
                req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                req.setValue("ETS2MacOptimizer", forHTTPHeaderField: "User-Agent")
                let (data, resp) = try await URLSession.shared.data(for: req)
                guard (resp as? HTTPURLResponse)?.statusCode == 200, let info = MoltenVKRelease.parse(data),
                      let asset = MoltenVKRelease.pickAsset(info.assets) else {
                    throw NSError(domain: "ETS2", code: 10, userInfo: [NSLocalizedDescriptionKey: "无法从 GitHub 获取发布信息，请稍后再试，或手动下载后用“选择新版并替换”。"])
                }
                let latest = MoltenVKRelease.version(fromTag: info.tag)
                if let cur = self.mvkSwap?.installedVersion ?? self.bundledMVKVersion, MachO.compare(latest, cur) != .orderedDescending {
                    self.alert = .init(title: "已是最新", message: "游戏当前的 MoltenVK \(cur) 不比官方最新版 \(latest) 旧，无需升级。")
                    return
                }
                self.busyMessage = "正在下载 \(asset.name)（\(ResourceAdvisor.format(bytes: UInt64(asset.size)))）…"
                let (file, dresp) = try await URLSession.shared.download(from: asset.url)
                guard (dresp as? HTTPURLResponse)?.statusCode == 200 else {
                    throw NSError(domain: "ETS2", code: 11, userInfo: [NSLocalizedDescriptionKey: "下载失败。"])
                }
                self.busyMessage = "正在解压…"
                let work = FileManager.default.temporaryDirectory.appendingPathComponent("moltenvk-\(UUID().uuidString)")
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: work) }
                let archive = work.appendingPathComponent(asset.name)
                try FileManager.default.moveItem(at: file, to: archive)
                let (code, out) = await Task.detached { AppModel.runAll("/usr/bin/tar", ["-xf", archive.path, "-C", work.path]) }.value
                guard code == 0, let dylib = MoltenVKRelease.findMacDylib(in: work) else {
                    throw NSError(domain: "ETS2", code: 12, userInfo: [NSLocalizedDescriptionKey: "解压失败或包内没有找到 macOS 版 libMoltenVK.dylib。\n\(out.prefix(300))"])
                }
                // 移到稳定位置后再替换（work 目录会在结束时删除）
                let keep = self.paths.toolData.appendingPathComponent("moltenvk-download", isDirectory: true)
                try? FileManager.default.removeItem(at: keep)
                try FileManager.default.createDirectory(at: keep, withIntermediateDirectories: true)
                let staged = keep.appendingPathComponent("libMoltenVK.dylib")
                try FileManager.default.copyItem(at: dylib, to: staged)
                self.busy = false
                self.installMoltenVK(candidate: staged, target: target, sign: sign, askConfirm: false)
            } catch {
                self.alert = .init(title: "自动升级失败", message: error.localizedDescription)
            }
        }
    }

    func restoreMoltenVK() {
        guard !isGameRunning else {
            alert = .init(title: "请先退出游戏", message: OptimizerError.gameRunning.localizedDescription)
            return
        }
        do {
            try swapper.restore()
            alert = .init(title: "已还原 MoltenVK", message: "游戏已换回自带的原版 MoltenVK。")
        } catch {
            alert = .init(title: "还原失败", message: error.localizedDescription)
        }
        refresh()
    }

    // MARK: 刷屏模组

    var modToggler: ModToggler { ModToggler(paths: paths) }

    /// 停用日志里报错最多、位于本地 mod/ 目录中的模组。
    func disableNoisyMods() {
        guard !isGameRunning else {
            alert = .init(title: "请先退出游戏", message: OptimizerError.gameRunning.localizedDescription)
            return
        }
        let names = logDiagnosis?.mods.map(\.message) ?? []
        let files = modToggler.localMatches(for: names)
        guard !files.isEmpty else {
            alert = .init(title: "没有可停用的本地模组", message: "日志中报错的模组不在本地 mod 文件夹中（可能来自创意工坊）。创意工坊模组请在游戏的模组管理器中停用。")
            return
        }
        do {
            try modToggler.disable(files)
            alert = .init(title: "已停用 \(files.count) 个模组", message: files.map(\.lastPathComponent).joined(separator: "\n") + "\n\n文件移到了 mod_disabled_by_optimizer 文件夹，随时可以恢复。")
        } catch {
            alert = .init(title: "停用失败", message: error.localizedDescription)
        }
        refresh()
    }

    func restoreDisabledMods() {
        do {
            try modToggler.restoreAll()
            alert = .init(title: "已恢复模组", message: "已把停用的模组移回 mod 文件夹。")
        } catch {
            alert = .init(title: "恢复失败", message: error.localizedDescription)
        }
        refresh()
    }

    /// 启动前自动退出占用大的后台应用（选项默认关闭）。
    func autoQuitHeavyAppsIfEnabled() async {
        guard options.autoQuitHeavyApps else { return }
        let snap = await ResourceMonitor.snapshot(interval: 0.5)
        let pids = ResourceAdvisor.candidates(snap).map(\.pid)
        for pid in pids { NSRunningApplication(processIdentifier: pid)?.terminate() }
        if !pids.isEmpty { try? await Task.sleep(nanoseconds: 1_500_000_000) }
    }

    func openMoltenVKReleases() {
        if let u = URL(string: "https://github.com/KhronosGroup/MoltenVK/releases") { NSWorkspace.shared.open(u) }
    }

    // MARK: 后台资源

    func refreshResources() {
        resourcesLoading = true
        Task { @MainActor in
            let snap = await ResourceMonitor.snapshot()
            self.resources = snap
            self.resourcesLoading = false
            self.updateSystemConditions()
            self.rebuildSuggestions()
        }
    }

    /// 礼貌地退出所选应用（应用会照常询问是否保存未保存的文档）。
    func quitApps(_ pids: Set<Int32>) {
        for pid in pids {
            NSRunningApplication(processIdentifier: pid)?.terminate()
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            self.refreshResources()
        }
    }

    // MARK: 照片修复

    func configureHotKey() {
        hotKey = nil
        hotKeyActive = false
        guard hotKeyEnabled else { return }
        hotKey = GlobalHotKey { [weak self] in
            guard let self else { return }
            Task { @MainActor in self.captureGameWindow() }
        }
        hotKeyActive = hotKey != nil
    }

    /// 读取最近的照片/截图并分析。
    func loadPhotos() {
        let p = paths
        Task.detached(priority: .utility) {
            let files = PhotoScanner.imageFiles(under: p.userData, limit: 120)
            let records = files.map { PhotoRecord(url: $0.0, modified: $0.1, stats: PhotoFixer.analyze($0.0)) }
            await MainActor.run {
                self.photos = records
                self.analyzedPaths = Set(records.map(\.url.path))
            }
        }
    }

    /// 游戏运行中每 10 秒检查一次新照片：Alpha=0 的自动无损修复；全黑的提示用 Vulkan 抓拍。
    func scanNewPhotos() {
        let since = lastPhotoScan.addingTimeInterval(-15)
        lastPhotoScan = Date()
        let files = PhotoScanner.imageFiles(under: paths.userData, since: since, limit: 50)
            .filter { !analyzedPaths.contains($0.0.path) }
        // 跳过本工具自己的抓拍
        for (url, date) in files where !url.lastPathComponent.hasPrefix("ets2_vk_") {
            analyzedPaths.insert(url.path)
            var rec = PhotoRecord(url: url, modified: date, stats: PhotoFixer.analyze(url))
            if rec.verdict == .transparent && photoAutoRepair {
                if (try? PhotoFixer.repairTransparent(url, backupDir: paths.photoBackupFolder)) != nil {
                    rec.repaired = true
                    NSSound(named: "Tink")?.play()
                }
            } else if rec.verdict == .black {
                blackPhotosThisSession += 1
                // 提示音：告诉玩家这张是黑图，可以按 ⌃⌥P 用 Vulkan 抓拍
                NSSound(named: "Funk")?.play()
            }
            photos.insert(rec, at: 0)
        }
    }

    func repair(_ record: PhotoRecord) {
        do {
            try PhotoFixer.repairTransparent(record.url, backupDir: paths.photoBackupFolder)
            if let i = photos.firstIndex(where: { $0.id == record.id }) {
                var r = PhotoRecord(url: record.url, modified: record.modified, stats: PhotoFixer.analyze(record.url))
                r.repaired = true
                photos[i] = r
            }
        } catch {
            alert = .init(title: "修复失败", message: error.localizedDescription)
        }
    }

    func repairAll() {
        var n = 0
        for r in photos where r.verdict == .transparent {
            if (try? PhotoFixer.repairTransparent(r.url, backupDir: paths.photoBackupFolder)) != nil { n += 1 }
        }
        loadPhotos()
        alert = .init(title: "修复完成", message: "已无损修复 \(n) 张照片，原图备份在：\n\(paths.photoBackupFolder.path)")
    }

    /// Vulkan 抓拍：用系统截图按原生分辨率抓取游戏窗口（绕开游戏内 Vulkan 回读的黑图问题）。
    func captureGameWindow() {
        thermal.refreshRunningState()
        guard let pid = thermal.gamePID else {
            NSSound.beep()
            return
        }
        if !PhotoFixer.hasCapturePermission {
            PhotoFixer.requestCapturePermission()
            alert = .init(title: "需要屏幕录制权限",
                          message: "Vulkan 抓拍使用系统截图。请在“系统设置 → 隐私与安全性 → 屏幕录制”中允许「ETS2 本体优化器」，然后重新打开本工具。")
            return
        }
        do {
            let url = try PhotoFixer.captureGameWindow(pid: pid, to: paths.screenshotFolder)
            lastCapture = url
            analyzedPaths.insert(url.path)
            photos.insert(PhotoRecord(url: url, modified: Date(), stats: PhotoFixer.analyze(url)), at: 0)
            NSSound(named: "Glass")?.play()
        } catch {
            NSSound.beep()
            alert = .init(title: "抓拍失败", message: error.localizedDescription)
        }
    }

    func openScreenshotFolder() {
        try? FileManager.default.createDirectory(at: paths.screenshotFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(paths.screenshotFolder)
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

        displayPixels = ResourceMonitor.nativePanelPixels()
        displayMaxRefresh = NSScreen.main.map { $0.maximumFramesPerSecond }
        gameInfo = GameInspector.inspect(paths: paths, appURL: appURL)
        refreshEngineInfo()
        steamArch = Self.steamAppURL().map(GameInspector.bundleArch) ?? .unknown
        gameModeTool = GameModeTool.find(developerDir: Self.runTool("/usr/bin/xcode-select", ["-p"]))
        do {
            config = try optimizer.loadConfig()
            loadError = nil
        } catch {
            config = nil
            loadError = error.localizedDescription
        }
        let state = optimizer.loadState()
        status = optimizer.status(gameInfo: gameInfo)
        backupList = optimizer.backups.list()
        thermal.autoProtect = state.autoThermalProtection
        benchmarkOn = state.benchmarkHUD
        updateSystemConditions()
        updateLiveVerification()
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

    /// 带上本机屏幕信息的选项（屏幕物理像素不持久化，每次重新检测）
    var effectiveOptions: OptimizationOptions {
        var o = options
        o.displayPixels = displayPixels
        o.displayMaxRefresh = displayMaxRefresh
        return o
    }

    func rebuildPlan() {
        plan = config == nil ? nil : try? optimizer.plan(profile: profile, options: effectiveOptions)
    }

    func rebuildSuggestions() {
        suggestions = Advisor.suggestions(game: gameInfo, config: config, status: status, mods: mods,
                                          isFanless: isFanless, system: system, live: live)
    }

    func updateSystemConditions() {
        var s = SystemConditions()
        s.lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        s.power = PowerSettings.parse(Self.runTool("/usr/bin/pmset", ["-g"]) ?? "")
        s.gameModeToolAvailable = gameModeTool != nil
        if isGameRunning, let pid = thermal.gamePID,
           let app = NSRunningApplication(processIdentifier: pid) {
            runningArch = RuntimeArch(cpuType: app.executableArchitecture)
        } else if !isGameRunning {
            runningArch = nil
        }
        s.resources = resources
        s.displayPixels = displayPixels
        s.installOnExternal = installOnExternal
        s.freeDiskBytes = freeDiskBytes
        s.log = logDiagnosis
        s.bundledMoltenVKVersion = mvkSwap?.originalVersion ?? bundledMVKVersion
        s.moltenVKSwapped = mvkSwap != nil
        s.rosetta = RosettaDiagnosis.diagnose(gameBinary: gameInfo.arch, running: runningArch,
                                              steamBinary: steamArch, isAppleSilicon: isAppleSilicon)
        if let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let cf = IOPSGetProvidingPowerSourceType(blob)?.takeUnretainedValue() {
            s.onBattery = (cf as String) == kIOPMBatteryPowerKey
        }
        if s != system {
            system = s
            rebuildSuggestions()
        }
    }

    /// 读取运行中游戏进程的真实 argv / 环境变量，验证 Vulkan 与 MoltenVK 参数是否生效。
    func updateLiveVerification() {
        guard isGameRunning, let pid = thermal.gamePID,
              let data = ProcessInspector.procArgs(pid: pid),
              let parsed = ProcArgs.parse(data) else {
            if live != nil { live = nil; rebuildSuggestions() }
            return
        }
        let v = LiveVerification(pid: pid, argv: parsed.argv, env: parsed.env, expected: optimizer.loadState().installedEnv)
        if v != live {
            live = v
            rebuildSuggestions()
        }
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
            var msg = "已应用「\(plan.profile.name)」。\n修改了 \(report.changedKeys.count) 项游戏配置"
            if report.launchOptionsWritten > 0 { msg += "，并为 \(report.launchOptionsWritten) 个 Steam 账号写入 -rdevice vk" }
            if report.envChanged { msg += "，注入 \(plan.options.environment.count) 项 MoltenVK 参数" }
            msg += "。\n优化前的文件已备份（\(report.backupID ?? "")）。"
            if !report.warnings.isEmpty { msg += "\n\n⚠️ " + report.warnings.joined(separator: "\n⚠️ ") }
            if plan.options.autoLaunch {
                msg += "\n\n正在自动重启 Steam，并以 Vulkan 启动游戏…"
                alert = .init(title: "优化完成", message: msg)
                refresh()
                restartSteamAndLaunch()
                return
            }
            alert = .init(title: "优化完成", message: msg, offerRestartSteam: report.needsSteamRestart || isSteamRunning)
        } catch {
            alert = .init(title: "优化失败", message: error.localizedDescription)
        }
        refresh()
    }

    func restoreOriginal() {
        thermal.refreshRunningState()
        do {
            var keys = try optimizer.restoreOriginal(gameRunning: isGameRunning, steamRunning: isSteamRunning)
            if swapper.isSwapped(), (try? swapper.restore()) != nil { keys.append("MoltenVK（换回游戏自带版本）") }
            alert = .init(title: "已还原", message: "已恢复 \(keys.count) 项为优化前的原值：\n\(keys.joined(separator: ", "))\n\n你在游戏中做的其他设置没有被改动。")
        } catch OptimizerError.steamRunning {
            alert = .init(title: "请先退出 Steam", message: OptimizerError.steamRunning.localizedDescription, offerQuitSteam: true)
        } catch OptimizerError.noBackup where swapper.isSwapped() && !isGameRunning {
            // 只替换过 MoltenVK、没有其他修改
            do {
                try swapper.restore()
                alert = .init(title: "已还原", message: "已把 MoltenVK 换回游戏自带的原版。")
            } catch {
                alert = .init(title: "还原失败", message: error.localizedDescription)
            }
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

    // MARK: 性能测试

    /// 开启 Metal HUD 并重启 Steam 启动游戏；游戏退出后自动关闭 HUD。
    func startBenchmark() {
        do {
            try optimizer.setBenchmarkHUD(true)
            benchmarkOn = true
            restartSteamAndLaunch()
        } catch {
            alert = .init(title: "无法开启性能测试", message: error.localizedDescription)
        }
    }

    func stopBenchmark() {
        try? optimizer.setBenchmarkHUD(false)
        benchmarkOn = false
    }

    // MARK: 散热保护

    func setAutoThermal(_ on: Bool) {
        var s = optimizer.loadState()
        s.autoThermalProtection = on
        try? optimizer.saveState(s)
        thermal.autoProtect = on
    }

    /// 游戏退出后：关闭性能测试 HUD；若本次游戏中出现过热（serious/critical）且开启了保护，自动切换到散热方案。
    private func gameSessionEnded(hadThermalPressure: Bool) {
        if optimizer.loadState().benchmarkHUD { stopBenchmark() }
        // 崩溃报告在进程退出几秒后才写入
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            self?.checkCrashes(announce: true)
        }
        releaseGameMode()
        scanNewPhotos()
        if blackPhotosThisSession > 0 {
            let n = blackPhotosThisSession
            blackPhotosThisSession = 0
            alert = .init(title: "本次游戏有 \(n) 张黑色照片",
                          message: "这些照片在保存时就没有画面数据，是游戏 Vulkan 渲染器内部的回读问题，无法从文件恢复。下次在 Photo Mode 中隐藏界面后按 ⌃⌥P，本工具会用系统截图按原生分辨率保存画面，不受这个问题影响。")
        }
        guard hadThermalPressure, thermal.autoProtect else { refresh(); return }
        var s = optimizer.loadState()
        s.thermalEventsLastSession += 1
        try? optimizer.saveState(s)
        guard s.appliedProfile != .thermal else { refresh(); return }
        Task { @MainActor [weak self] in
            // 等游戏把 config.cfg 写完再修改
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard let self else { return }
            self.thermal.refreshRunningState()
            var opts = self.effectiveOptions
            opts.framePolicy = .vsync
            guard !self.isGameRunning,
                  let plan = try? self.optimizer.plan(profile: .thermal, options: opts),
                  (try? self.optimizer.apply(plan, gameRunning: false, steamRunning: self.isSteamRunning)) != nil else {
                self.refresh(); return
            }
            self.profile = .thermal
            self.refresh()
            self.alert = .init(title: "已自动启用散热保护",
                               message: "刚才的游戏过程中 Mac 进入了较高的热压力状态（系统已经降频）。已切换到「无风扇散热保护」方案，下次启动游戏生效。你随时可以切回其他方案。")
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
        if let url = SteamLaunchOptions.launchURL(extraArgs: SteamLaunchOptions.vulkanArgs + options.extraLaunchArgs) {
            NSWorkspace.shared.open(url)
        }
    }

    func quitSteam() {
        NSRunningApplication.runningApplications(withBundleIdentifier: ThermalMonitor.steamBundleID).forEach { $0.terminate() }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            self?.thermal.refreshRunningState()
        }
    }

    /// 退出 Steam → 等它完全退出（期间若有待写入的启动选项就写入）→ 通过 steam:// 链接重新启动 Steam 并运行游戏。
    /// 重新启动的 Steam 会继承 launchd 会话中的 MoltenVK 变量，游戏再从 Steam 继承。
    func restartSteamAndLaunch() {
        restartSteam(launchGame: true)
    }

    /// launchGame=false 时只重启 Steam（然后执行 then）。
    func restartSteam(launchGame: Bool, then: (() -> Void)? = nil) {
        guard !isGameRunning else {
            alert = .init(title: "请先退出游戏", message: OptimizerError.gameRunning.localizedDescription)
            return
        }
        busy = true
        busyMessage = "正在重启 Steam…"
        Task { @MainActor [weak self] in
            guard let self else { return }
            let steamApps = NSRunningApplication.runningApplications(withBundleIdentifier: ThermalMonitor.steamBundleID)
            steamApps.forEach { $0.terminate() }
            for _ in 0..<60 where !steamApps.allSatisfy(\.isTerminated) {
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            self.thermal.refreshRunningState()
            if self.isSteamRunning {
                self.busy = false
                self.alert = .init(title: "Steam 没有退出", message: "请手动退出 Steam（菜单栏 Steam → 退出 Steam）后再试。")
                return
            }
            // Steam 已退出：补写之前因 Steam 运行而跳过的启动选项与 Overlay
            if let plan = try? self.optimizer.plan(profile: self.profile, options: self.effectiveOptions),
               self.optimizer.loadState().appliedProfile != nil,
               plan.launchOptions.contains(where: \.willChange) {
                _ = try? self.optimizer.apply(plan, gameRunning: false, steamRunning: false)
            }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if launchGame {
                await self.autoQuitHeavyAppsIfEnabled()
                self.forceGameModeIfEnabled()
                self.launchWithVulkan()
            } else {
                if let steam = AppModel.steamAppURL() {
                    NSWorkspace.shared.openApplication(at: steam, configuration: NSWorkspace.OpenConfiguration(),
                                                       completionHandler: { _, _ in })
                }
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                then?()
            }
            self.busy = false
            self.busyMessage = ""
            self.refresh()
        }
    }
}

// MARK: - 底层运行环境

extension AppModel {
    static func runTool(_ exe: String, _ args: [String]) -> String? {
        let (code, out) = EnvironmentInjector.defaultRun(exe, args)
        return code == 0 ? out : nil
    }

    static func steamAppURL() -> URL? {
        let fm = FileManager.default
        if let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: ThermalMonitor.steamBundleID) { return u }
        return ["/Applications/Steam.app", fm.homeDirectoryForCurrentUser.path + "/Applications/Steam.app"]
            .map { URL(fileURLWithPath: $0) }
            .first { fm.fileExists(atPath: $0.path) }
    }

    /// 以管理员权限执行 pmset（系统会弹出密码框）。
    func runPmset(_ args: String, success: String) {
        let script = "do shell script \"/usr/bin/pmset -a \(args)\" with administrator privileges"
        var err: NSDictionary?
        NSAppleScript(source: script)?.executeAndReturnError(&err)
        if let err, (err[NSAppleScript.errorNumber] as? Int) != -128 {
            alert = .init(title: "设置失败", message: "\(err[NSAppleScript.errorMessage] ?? err)")
        } else if err == nil {
            alert = .init(title: "已设置", message: success)
        }
        updateSystemConditions()
    }

    func setDiscreteGPU(_ on: Bool) {
        runPmset("gpuswitch \(on ? 1 : 2)", success: on ? "已设置为始终使用独立显卡。" : "已恢复自动切换显卡。")
    }

    func disableLowPowerMode() {
        runPmset("lowpowermode 0", success: "已关闭低电量模式。")
    }

    func setHighPowerMode(_ on: Bool) {
        runPmset("powermode \(on ? 2 : 0)", success: on ? "已切换到高性能模式（仅在接通电源时有效）。" : "已恢复为自动能耗模式。")
    }

    /// 游戏期间强制开启游戏模式（需要 Xcode 中的 gamepolicyctl）。
    func forceGameModeIfEnabled() {
        guard options.forceGameMode, let tool = gameModeTool else { return }
        if Self.runTool(tool, ["game-mode", "set", "on"]) != nil { gameModeForced = true }
    }

    func releaseGameMode() {
        guard gameModeForced, let tool = gameModeTool else { return }
        _ = Self.runTool(tool, ["game-mode", "set", "auto"])
        gameModeForced = false
    }

    /// 原生直启：不经过 Steam 启动器，直接以 arm64 架构启动游戏，同时带上 Vulkan 参数与 MoltenVK 环境变量。
    /// 如果游戏要求经 Steam 重启自身，它会交给已运行的 Steam；此时可在“运行中验证”里查看实际结果。
    func launchNativeDirect() {
        guard let appURL else {
            alert = .init(title: "未找到游戏", message: OptimizerError.gameNotFound.localizedDescription)
            return
        }
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.arguments = SteamLaunchOptions.vulkanArgs + options.extraLaunchArgs
        var env = ProcessInfo.processInfo.environment
        for (k, v) in optimizer.loadState().installedEnv { env[k] = v }
        for k in MoltenVKTuning.debugKeys where options.cleanDebugEnv { env[k] = nil }
        cfg.environment = env
        if isAppleSilicon && gameInfo.arch != .x86_64 {
            cfg.architecture = cpu_type_t(0x0100_000C) // CPU_TYPE_ARM64
        }
        cfg.activates = true
        forceGameModeIfEnabled()
        NSWorkspace.shared.openApplication(at: appURL, configuration: cfg) { _, error in
            if let error {
                Task { @MainActor in
                    self.alert = .init(title: "启动失败", message: error.localizedDescription)
                }
            }
        }
    }

    /// 在 Finder 中显示游戏，方便取消“使用 Rosetta 打开”。
    func revealGameForRosetta() {
        guard let appURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([appURL])
        alert = .init(title: "取消“使用 Rosetta 打开”",
                      message: "已在 Finder 中选中游戏。请按 ⌘I（显示简介），在“通用”里取消勾选“使用 Rosetta 打开”，然后重新启动游戏。")
    }
}

func sysctlInt(_ name: String) -> Int32? {
    var v: Int32 = 0
    var size = MemoryLayout<Int32>.size
    return sysctlbyname(name, &v, &size, nil, 0) == 0 ? v : nil
}

/// 读取同一用户下其他进程的参数与环境变量（sysctl KERN_PROCARGS2）。
enum ProcessInspector {
    static func procArgs(pid: pid_t) -> Data? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0 else { return nil }
        return Data(buf.prefix(size))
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
