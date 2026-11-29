import Foundation

/// 记录本工具对某个值所做修改之前的原值。
public struct OriginalValue: Codable, Equatable {
    public var value: String?
    public init(_ value: String?) { self.value = value }
}

/// 持久化状态：`~/Library/Application Support/ETS2MacOptimizer/state.json`
public struct OptimizerState: Codable, Equatable {
    public var appliedProfile: OptimizationProfile?
    public var options: OptimizationOptions?
    public var appliedAt: Date?
    public var lastBackupID: String?
    /// 每个 config.cfg 路径 → 变量名 → 本工具**第一次**修改前的值。
    /// 一键还原时只把这些变量改回去，不会覆盖用户之后在游戏里调整的其他设置。
    public var originalConfigValues: [String: [String: OriginalValue]] = [:]
    /// localconfig.vdf 路径 → 第一次修改前的 LaunchOptions。
    public var originalLaunchOptions: [String: OriginalValue] = [:]
    /// localconfig.vdf 路径 → 第一次修改前的 OverlayAppEnable。
    public var originalOverlay: [String: OriginalValue] = [:]
    /// 本工具注入到 launchd 会话中的环境变量
    public var installedEnv: [String: String] = [:]
    /// 无风扇降频保护：检测到过热后，在游戏退出时自动切换到散热方案。
    public var autoThermalProtection = false
    public var thermalEventsLastSession = 0
    /// 性能测试模式（Metal HUD）是否开启，游戏退出后自动关闭
    public var benchmarkHUD = false
    /// 被清除的调试环境变量原值（还原时恢复）
    public var originalDebugEnv: [String: String] = [:]

    public init() {}

    public var hasModifications: Bool {
        !originalConfigValues.isEmpty || !originalLaunchOptions.isEmpty || !originalOverlay.isEmpty || !installedEnv.isEmpty
            || !originalDebugEnv.isEmpty
    }

    enum CodingKeys: String, CodingKey {
        case appliedProfile, options, appliedAt, lastBackupID, originalConfigValues, originalLaunchOptions
        case originalOverlay, installedEnv, autoThermalProtection, thermalEventsLastSession, benchmarkHUD, originalDebugEnv
    }

    /// 逐字段宽松解码：旧版本写的 state.json 缺少新字段时也能读取，不会丢失还原所需的原值。
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        appliedProfile = try? c.decodeIfPresent(OptimizationProfile.self, forKey: .appliedProfile)
        options = try? c.decodeIfPresent(OptimizationOptions.self, forKey: .options)
        appliedAt = try? c.decodeIfPresent(Date.self, forKey: .appliedAt)
        lastBackupID = try? c.decodeIfPresent(String.self, forKey: .lastBackupID)
        originalConfigValues = (try? c.decodeIfPresent([String: [String: OriginalValue]].self, forKey: .originalConfigValues)) ?? [:]
        originalLaunchOptions = (try? c.decodeIfPresent([String: OriginalValue].self, forKey: .originalLaunchOptions)) ?? [:]
        originalOverlay = (try? c.decodeIfPresent([String: OriginalValue].self, forKey: .originalOverlay)) ?? [:]
        installedEnv = (try? c.decodeIfPresent([String: String].self, forKey: .installedEnv)) ?? [:]
        autoThermalProtection = (try? c.decodeIfPresent(Bool.self, forKey: .autoThermalProtection)) ?? false
        thermalEventsLastSession = (try? c.decodeIfPresent(Int.self, forKey: .thermalEventsLastSession)) ?? 0
        benchmarkHUD = (try? c.decodeIfPresent(Bool.self, forKey: .benchmarkHUD)) ?? false
        originalDebugEnv = (try? c.decodeIfPresent([String: String].self, forKey: .originalDebugEnv)) ?? [:]
    }
}

public enum ChangeStatus: Equatable {
    case willChange
    case alreadyOptimal
    /// config.cfg 中没有该变量且规则不允许追加（当前游戏版本可能不支持）
    case notPresent
}

public struct PlannedChange: Identifiable, Equatable {
    public var id: String { rule.key }
    public let rule: TweakRule
    public let current: String?
    public let target: String?
    public let status: ChangeStatus
}

/// 一个 Steam 账号（localconfig.vdf）中 ETS2 条目的修改。
public struct LaunchOptionChange: Equatable {
    public let vdf: URL
    public let before: String?
    public let after: String
    public let overlayBefore: String?
    /// nil 表示不修改 Overlay 设置
    public let overlayAfter: String?

    public var launchWillChange: Bool { (before ?? "") != after }
    public var overlayWillChange: Bool { overlayAfter != nil && overlayAfter != overlayBefore }
    public var willChange: Bool { launchWillChange || overlayWillChange }
    public var accountID: String { vdf.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent }
}

public struct EnvChange: Identifiable, Equatable {
    public var id: String { tweak.key }
    public let tweak: EnvTweak
    public let current: String?
    public var willChange: Bool { current != tweak.value }
}

public struct OptimizationPlan: Equatable {
    public let profile: OptimizationProfile
    public let options: OptimizationOptions
    public let configURL: URL
    public let changes: [PlannedChange]
    public let launchOptions: [LaunchOptionChange]
    public let environment: [EnvChange]
    /// 会话中发现的调试环境变量（将被清除）
    public let debugEnv: [String: String]

    public var effectiveChanges: [PlannedChange] { changes.filter { $0.status == .willChange } }
    public var maxImpact: VisualImpact { effectiveChanges.map(\.rule.impact).max() ?? .unchanged }
    public var totalChangeCount: Int {
        effectiveChanges.count + launchOptions.filter(\.willChange).count + environment.filter(\.willChange).count + debugEnv.count
    }
}

public struct ApplyReport: Equatable {
    public var changedKeys: [String] = []
    public var launchOptionsWritten = 0
    public var envChanged = false
    public var warnings: [String] = []
    public var backupID: String?
    /// 需要重启 Steam 才能让启动参数 / MoltenVK 参数生效
    public var needsSteamRestart = false
}

public struct OptimizationStatus: Equatable {
    public var appliedProfile: OptimizationProfile?
    public var appliedAt: Date?
    /// 当前 config.cfg 中已符合方案的规则数 / 规则总数（排除不存在的变量）
    public var compliant = 0
    public var applicable = 0
    /// 被游戏或用户改回去的项（例如在游戏设置里重新调高了画质）
    public var drifted: [String] = []
    public var configRenderer: String?
    public var configVsync: String?
    public var launchRDevice: String?
    public var lastRenderer: Renderer = .unknown
    public var overlayDisabled = false
    /// 当前 launchd 会话中的 MoltenVK 变量
    public var sessionEnv: [String: String] = [:]
    public var expectedEnv: [String: String] = [:]

    public init() {}

    public var envActive: Bool { !expectedEnv.isEmpty && expectedEnv.allSatisfy { sessionEnv[$0.key] == $0.value } }
    public var vulkanForced: Bool { launchRDevice == "vk" }
}

/// 一键优化 / 还原的核心流程。
public final class Optimizer {
    public let paths: GamePaths
    public let backups: BackupManager
    public var injector: EnvironmentInjector
    public var stateURL: URL { paths.toolData.appendingPathComponent("state.json") }
    private let fm = FileManager.default

    public init(paths: GamePaths = GamePaths(), injector: EnvironmentInjector? = nil) {
        self.paths = paths
        backups = BackupManager(toolData: paths.toolData)
        self.injector = injector ?? EnvironmentInjector(home: paths.home)
    }

    // MARK: 状态

    public func loadState() -> OptimizerState {
        guard let data = try? Data(contentsOf: stateURL),
              let s = try? BackupManager.decoder.decode(OptimizerState.self, from: data) else { return OptimizerState() }
        return s
    }

    public func saveState(_ s: OptimizerState) throws {
        try fm.createDirectory(at: paths.toolData, withIntermediateDirectories: true)
        try BackupManager.encoder.encode(s).write(to: stateURL, options: .atomic)
    }

    public func loadConfig() throws -> ConfigFile {
        guard fm.fileExists(atPath: paths.globalConfig.path) else {
            throw OptimizerError.userDataNotFound(paths.globalConfig.path)
        }
        return try ConfigFile(contentsOf: paths.globalConfig)
    }

    // MARK: 计划（优化前后对比）

    public func plan(profile: OptimizationProfile, options: OptimizationOptions) throws -> OptimizationPlan {
        let cfg = try loadConfig()
        let state = loadState()
        let changes = profile.rules(options: options).map { rule -> PlannedChange in
            let current = cfg.value(for: rule.key)
            if current == nil && !rule.addIfMissing {
                return PlannedChange(rule: rule, current: nil, target: nil, status: .notPresent)
            }
            if let target = rule.operation.target(current: current) {
                return PlannedChange(rule: rule, current: current, target: target, status: .willChange)
            }
            return PlannedChange(rule: rule, current: current, target: current, status: .alreadyOptimal)
        }

        var launch: [LaunchOptionChange] = []
        for vdf in paths.steamLocalConfigs() {
            guard let text = try? String(contentsOf: vdf, encoding: .utf8),
                  let root = try? VDF.parse(text) else { continue }
            let before = SteamLaunchOptions.read(root)
            // 以本工具第一次修改前的原值为基础计算，切换选项（如取消“跳过开场”）时结果保持一致
            let base = state.originalLaunchOptions[vdf.path].map(\.value) ?? before
            let after = SteamLaunchOptions.forcingVulkan(base, extraArgs: options.extraLaunchArgs)
            let overlayBefore = SteamLaunchOptions.readOverlay(root)
            let overlayAfter: String? = options.disableSteamOverlay
                ? "0"
                : state.originalOverlay[vdf.path].map { $0.value ?? "1" }
            launch.append(LaunchOptionChange(vdf: vdf, before: before, after: after,
                                             overlayBefore: overlayBefore, overlayAfter: overlayAfter))
        }

        let wanted = options.moltenVK ? MoltenVKTuning.tweaks(includeExperimental: options.moltenVKExperimental) : []
        let env = wanted.map { EnvChange(tweak: $0, current: injector.current($0.key)) }

        var debug: [String: String] = [:]
        if options.cleanDebugEnv {
            for key in MoltenVKTuning.debugKeys {
                if let v = injector.current(key) { debug[key] = v }
            }
        }

        return OptimizationPlan(profile: profile, options: options, configURL: paths.globalConfig,
                                changes: changes, launchOptions: launch, environment: env, debugEnv: debug)
    }

    // MARK: 应用

    /// 执行优化。调用前必须确认游戏未运行；Steam 运行时只修改 config.cfg 与会话环境并给出警告。
    public func apply(_ plan: OptimizationPlan, gameRunning: Bool, steamRunning: Bool) throws -> ApplyReport {
        if gameRunning { throw OptimizerError.gameRunning }
        var report = ApplyReport()
        var state = loadState()

        let steamTargets = steamRunning ? [] : plan.launchOptions.filter(\.willChange)
        if steamRunning, plan.launchOptions.contains(where: \.willChange) {
            report.warnings.append("Steam 正在运行，未写入启动选项与 Overlay 设置。请点击“重启 Steam 并以 Vulkan 启动”，或退出 Steam 后再点一次“一键优化”。")
        }
        if plan.launchOptions.isEmpty {
            report.warnings.append("未找到 Steam 用户配置，无法写入启动选项。已在 config.cfg 中设置 r_device。")
        }

        // 1. 备份
        let manifest = try backups.createBackup(
            files: [plan.configURL] + steamTargets.map(\.vdf),
            launchOptions: steamTargets.map { ($0.vdf, $0.before) },
            profile: plan.profile.rawValue,
            note: "应用「\(plan.profile.name)」前的自动备份")
        report.backupID = manifest.id

        // 2. config.cfg（以磁盘上的最新内容为准重新计算，避免计划过期）
        let rules = plan.profile.rules(options: plan.options)
        var cfg = try ConfigFile(contentsOf: plan.configURL)
        var originals = state.originalConfigValues[plan.configURL.path] ?? [:]
        for rule in rules {
            let current = cfg.value(for: rule.key)
            if current == nil && !rule.addIfMissing { continue }
            guard let target = rule.operation.target(current: current) else { continue }
            if originals[rule.key] == nil { originals[rule.key] = OriginalValue(current) }
            cfg.set(rule.key, to: target)
            report.changedKeys.append(rule.key)
        }
        // 此前用更激进的方案改过、而当前方案不再包含的项，恢复原值
        let currentKeys = Set(rules.map(\.key))
        for (key, orig) in originals where !currentKeys.contains(key) {
            if let v = orig.value { cfg.set(key, to: v) } else { cfg.remove(key) }
            originals[key] = nil
            report.changedKeys.append(key)
        }
        try cfg.write(to: plan.configURL)
        state.originalConfigValues[plan.configURL.path] = originals.isEmpty ? nil : originals

        // 3. Steam 启动选项与 Overlay
        for change in steamTargets {
            let text = try String(contentsOf: change.vdf, encoding: .utf8)
            var root = try VDF.parse(text)
            let before = SteamLaunchOptions.read(root)
            if state.originalLaunchOptions[change.vdf.path] == nil {
                state.originalLaunchOptions[change.vdf.path] = OriginalValue(before)
            }
            let base = state.originalLaunchOptions[change.vdf.path]?.value
            SteamLaunchOptions.write(SteamLaunchOptions.forcingVulkan(base, extraArgs: plan.options.extraLaunchArgs), into: &root)

            let overlayBefore = SteamLaunchOptions.readOverlay(root)
            if plan.options.disableSteamOverlay {
                if state.originalOverlay[change.vdf.path] == nil {
                    state.originalOverlay[change.vdf.path] = OriginalValue(overlayBefore)
                }
                SteamLaunchOptions.writeOverlay("0", into: &root)
            } else if let orig = state.originalOverlay[change.vdf.path] {
                SteamLaunchOptions.writeOverlay(orig.value, into: &root)
                state.originalOverlay[change.vdf.path] = nil
            }
            try Data(VDF.serialize(root).utf8).write(to: change.vdf, options: .atomic)
            report.launchOptionsWritten += 1
        }

        // 4. MoltenVK 环境变量（launchd 会话 + 登录项）
        let env = plan.options.environment
        if env != state.installedEnv || plan.environment.contains(where: \.willChange) {
            try injector.apply(env, previouslyInstalled: state.installedEnv)
            report.envChanged = true
            if steamRunning { report.needsSteamRestart = true }
        }
        state.installedEnv = env

        // 5. 清除调试环境变量（只记录第一次清除前的原值）
        for (key, value) in plan.debugEnv {
            if state.originalDebugEnv[key] == nil { state.originalDebugEnv[key] = value }
            injector.unset(key)
            report.envChanged = true
            if steamRunning { report.needsSteamRestart = true }
        }
        if steamRunning && !plan.launchOptions.filter(\.willChange).isEmpty { report.needsSteamRestart = true }
        if report.needsSteamRestart && report.envChanged {
            report.warnings.append("MoltenVK 参数只对之后启动的 Steam 生效：请重启 Steam（工具里的“重启 Steam 并以 Vulkan 启动”会自动完成）。")
        }

        state.appliedProfile = plan.profile
        state.options = plan.options
        state.appliedAt = Date()
        state.lastBackupID = manifest.id
        try saveState(state)
        return report
    }

    // MARK: 还原

    /// 一键还原：把本工具改过的每个变量 / 启动选项 / Overlay / 环境变量恢复为第一次修改前的值。
    /// 其余设置（例如你之后在游戏里改的分辨率）保持不变。
    public func restoreOriginal(gameRunning: Bool, steamRunning: Bool) throws -> [String] {
        if gameRunning { throw OptimizerError.gameRunning }
        var state = loadState()
        guard state.hasModifications else { throw OptimizerError.noBackup }
        let touchesSteam = !state.originalLaunchOptions.isEmpty || !state.originalOverlay.isEmpty
        if steamRunning && touchesSteam { throw OptimizerError.steamRunning }

        // 还原前再备份一次当前状态，防止误操作
        let cfgPaths = state.originalConfigValues.keys.map { URL(fileURLWithPath: $0) }
        let vdfPaths = Set(state.originalLaunchOptions.keys).union(state.originalOverlay.keys).map { URL(fileURLWithPath: $0) }
        try backups.createBackup(files: cfgPaths + vdfPaths, launchOptions: [], profile: "restore",
                                 note: "一键还原前的自动备份")

        var restored: [String] = []
        for (path, values) in state.originalConfigValues {
            let url = URL(fileURLWithPath: path)
            guard fm.fileExists(atPath: path) else { continue }
            var cfg = try ConfigFile(contentsOf: url)
            for (key, orig) in values {
                if let v = orig.value { cfg.set(key, to: v) } else { cfg.remove(key) }
                restored.append(key)
            }
            try cfg.write(to: url)
        }
        for path in vdfPaths.map(\.path) {
            let url = URL(fileURLWithPath: path)
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            var root = try VDF.parse(text)
            if let orig = state.originalLaunchOptions[path] {
                SteamLaunchOptions.write(orig.value, into: &root)
                restored.append("Steam 启动选项")
            }
            if let orig = state.originalOverlay[path] {
                SteamLaunchOptions.writeOverlay(orig.value, into: &root)
                restored.append("Steam Overlay")
            }
            try Data(VDF.serialize(root).utf8).write(to: url, options: .atomic)
        }
        if !state.installedEnv.isEmpty || state.benchmarkHUD {
            var all = state.installedEnv
            if state.benchmarkHUD { all[MoltenVKTuning.hud.key] = "1" }
            injector.removeAll(all)
            restored.append("MoltenVK 环境变量")
        }
        for (key, value) in state.originalDebugEnv {
            injector.set(key, value)
            restored.append("调试环境变量")
        }
        state.originalDebugEnv = [:]
        state.originalConfigValues = [:]
        state.originalLaunchOptions = [:]
        state.originalOverlay = [:]
        state.installedEnv = [:]
        state.benchmarkHUD = false
        state.appliedProfile = nil
        state.appliedAt = nil
        try saveState(state)
        return Array(Set(restored)).sorted()
    }

    /// 从某个完整文件备份恢复（高级）。会整体覆盖 config.cfg 与 localconfig.vdf。
    public func restoreBackup(_ manifest: BackupManifest, gameRunning: Bool, steamRunning: Bool) throws {
        if gameRunning { throw OptimizerError.gameRunning }
        let touchesSteam = manifest.files.contains { $0.originalPath.hasSuffix("localconfig.vdf") }
        if steamRunning && touchesSteam { throw OptimizerError.steamRunning }
        try backups.restoreFiles(manifest)
        var state = loadState()
        // 整体恢复后，之前记录的文件原值已失效；环境变量一并移除
        injector.removeAll(state.installedEnv)
        state.originalConfigValues = [:]
        state.originalLaunchOptions = [:]
        state.originalOverlay = [:]
        state.installedEnv = [:]
        state.appliedProfile = nil
        state.appliedAt = nil
        try saveState(state)
    }

    // MARK: 环境自愈

    /// 让会话环境与当前选项一致：清除旧版本默认注入、现已认定有风险的变量（例如异步队列提交）。
    /// 返回被移除的变量名；非空时需要重启 Steam 才能对游戏生效。
    @discardableResult
    public func reconcileEnvironment(options: OptimizationOptions) throws -> [String] {
        var state = loadState()
        guard !state.installedEnv.isEmpty else { return [] }
        let desired = options.environment
        let removed = state.installedEnv.keys.filter { desired[$0] == nil }.sorted()
        guard !removed.isEmpty || desired != state.installedEnv else { return [] }
        try injector.apply(desired, previouslyInstalled: state.installedEnv)
        state.installedEnv = desired
        state.options = options
        try saveState(state)
        return removed
    }

    // MARK: 性能测试（Metal HUD）

    /// 开关 Metal 性能 HUD。HUD 通过会话环境变量生效，需要重启 Steam；游戏退出后应调用 setBenchmarkHUD(false)。
    public func setBenchmarkHUD(_ on: Bool) throws {
        var state = loadState()
        if on { injector.set(MoltenVKTuning.hud.key, MoltenVKTuning.hud.value) } else { injector.unset(MoltenVKTuning.hud.key) }
        state.benchmarkHUD = on
        try saveState(state)
    }

    // MARK: 状态检测

    public func status(gameInfo: GameInfo) -> OptimizationStatus {
        let state = loadState()
        var st = OptimizationStatus()
        st.appliedProfile = state.appliedProfile
        st.appliedAt = state.appliedAt
        st.lastRenderer = gameInfo.lastRenderer
        if let cfg = try? loadConfig() {
            st.configRenderer = cfg.value(for: "r_device")
            st.configVsync = cfg.value(for: "r_vsync")
            if let profile = state.appliedProfile {
                for rule in profile.rules(options: state.options ?? OptimizationOptions()) {
                    let cur = cfg.value(for: rule.key)
                    if cur == nil && !rule.addIfMissing { continue }
                    st.applicable += 1
                    if rule.operation.target(current: cur) == nil { st.compliant += 1 } else { st.drifted.append(rule.key) }
                }
            }
        }
        for vdf in paths.steamLocalConfigs() {
            guard let text = try? String(contentsOf: vdf, encoding: .utf8), let root = try? VDF.parse(text) else { continue }
            if let d = SteamLaunchOptions.rdevice(in: SteamLaunchOptions.read(root)), st.launchRDevice != "vk" {
                st.launchRDevice = d
            }
            if SteamLaunchOptions.readOverlay(root) == "0" { st.overlayDisabled = true }
        }
        st.expectedEnv = state.installedEnv
        for key in state.installedEnv.keys {
            if let v = injector.current(key) { st.sessionEnv[key] = v }
        }
        return st
    }
}
